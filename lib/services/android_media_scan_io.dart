import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart' hide LatLng;

import 'folder_types.dart';

export 'phone_library_ids.dart';
import 'geo.dart';
import 'local_fs.dart';
import 'video_gps.dart';
import '../models/library_media.dart' show phoneRelativePath;

export '../models/library_media.dart'
    show phoneAssetIdFromRelativePath, phoneRelativePath;

const _installerChannel = MethodChannel('medyaatlas/installer');

/// Native FileProvider ile APK kurulum ekranını aç (open_filex yerine).
Future<String?> installApkFile(String path) async {
  if (kIsWeb || !Platform.isAndroid) return 'Yalnızca Android.';
  try {
    final can = await _installerChannel.invokeMethod<bool>('canInstallPackages');
    if (can == false) {
      await _installerChannel.invokeMethod<void>('openInstallSettings');
      return 'Bilinmeyen uygulamalar iznini açıp tekrar Güncelle’ye basın.';
    }
    await _installerChannel.invokeMethod<void>('installApk', {'path': path});
    // Native taraf finishAndRemoveTask + killProcess yapar; Dart tarafı
    // yedek olarak da süreci bırakır (eski APK’ya geri dönüş olmasın).
    unawaited(Future<void>.delayed(const Duration(milliseconds: 700), () {
      SystemNavigator.pop();
    }));
    return null;
  } on PlatformException catch (e) {
    return e.message ?? 'Kurulum açılamadı (${e.code}).';
  } catch (e) {
    return 'Kurulum: $e';
  }
}

/// APK’yı uygulama dosya alanına indirmek için klasör.
Future<Directory> apkDownloadDirectory() async {
  if (Platform.isAndroid) {
    try {
      final ext = await getExternalStorageDirectory();
      if (ext != null) {
        final dir = Directory(p.join(ext.path, 'updates'));
        if (!await dir.exists()) await dir.create(recursive: true);
        return dir;
      }
    } catch (_) {}
  }
  final tmp = await getTemporaryDirectory();
  final dir = Directory(p.join(tmp.path, 'updates'));
  if (!await dir.exists()) await dir.create(recursive: true);
  return dir;
}

bool looksLikeApk(Object file) {
  if (file is! File) return false;
  try {
    final raf = file.openSync();
    final magic = raf.readSync(4);
    raf.closeSync();
    // ZIP/APK: PK\x03\x04
    return magic.length == 4 &&
        magic[0] == 0x50 &&
        magic[1] == 0x4b &&
        magic[2] == 0x03 &&
        magic[3] == 0x04;
  } catch (_) {
    return false;
  }
}

/// `phone/<assetId>` relativePath — başlık indekse girmez (yeniden tara çift eklemesin).

/// Telefondaki tüm yerel foto/videoları MediaStore / Photos üzerinden tara.
///
/// Android 10+: GPS için [AssetEntity.latlngAsync] gerekir (`latitude`
/// getter boş kalır). ACCESS_MEDIA_LOCATION + mediaLocation: true şart.
///
/// [knownAssetIds]: zaten indekste — dosya IO atlanır (yeniden tara hızlı).
/// [needGpsAssetIds]: bilinen ama GPS’siz — yalnızca MediaStore lat/lng.
Future<FolderPickResult> scanEntirePhoneMedia({
  int maxAssets = 8000,
  void Function(String status)? onProgress,
  Set<String>? knownAssetIds,
  Set<String>? needGpsAssetIds,
}) async {
  await _ensurePhoneMediaPermission();
  onProgress?.call('Telefon medyası listeleniyor…');
  final album = await _allPhotosAlbum();
  if (album == null) {
    return const FolderPickResult(folderName: 'Tüm telefon', items: []);
  }
  return _scanAlbumAssets(
    album,
    folderName: 'Tüm telefon',
    maxAssets: maxAssets,
    onProgress: onProgress,
    knownAssetIds: knownAssetIds,
    needGpsAssetIds: needGpsAssetIds,
  );
}

/// iPhone Fotoğraflar albümü veya klasörü — listeden seçilir.
class PhoneLibraryChoice {
  const PhoneLibraryChoice({
    required this.id,
    required this.name,
    required this.count,
    required this.isFolder,
  });

  final String id;
  final String name;
  final int count;
  final bool isFolder;
}

/// Kullanıcı albümleri, akıllı albümler ve tüm fotoğraflar.
Future<List<PhoneLibraryChoice>> listPhoneAlbums() async {
  await _ensurePhoneMediaPermission();
  final paths = await PhotoManager.getAssetPathList(
    type: RequestType.common,
    hasAll: true,
    onlyAll: false,
    filterOption: _phoneFilter(),
  );
  final out = <PhoneLibraryChoice>[];
  for (final path in paths) {
    if (path.albumType != 1) continue;
    final subtype = path.albumTypeEx?.darwin?.subtype;
    if (subtype == PMDarwinAssetCollectionSubtype.smartAlbumAllHidden) {
      continue;
    }
    var count = 0;
    try {
      count = await path.assetCountAsync;
    } catch (_) {}
    final rawName = path.name.trim().isEmpty ? 'Albüm' : path.name.trim();
    final name = path.isAll ? 'Tüm fotoğraflar' : rawName;
    out.add(
      PhoneLibraryChoice(
        id: path.id,
        name: name,
        count: count,
        isFolder: false,
      ),
    );
  }
  out.sort((a, b) {
    if (a.name == 'Tüm fotoğraflar') return -1;
    if (b.name == 'Tüm fotoğraflar') return 1;
    if (a.name == b.name) return b.count.compareTo(a.count);
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return out;
}

/// Fotoğraflar uygulamasındaki klasörler; iç içe klasörler de listelenir.
Future<List<PhoneLibraryChoice>> listPhonePhotoFolders() async {
  await _ensurePhoneMediaPermission();
  final all = await _allPhotosAlbum();
  if (all == null) return const [];
  final roots = await all.getSubPathList();
  final out = <PhoneLibraryChoice>[];

  Future<int> walk(AssetPathEntity path, String prefix) async {
    if (path.albumType != 2) return 0;
    final rawName = path.name.trim().isEmpty ? 'Klasör' : path.name.trim();
    final name = prefix.isEmpty ? rawName : '$prefix / $rawName';
    List<AssetPathEntity> children = const [];
    try {
      children = await path.getSubPathList();
    } catch (_) {}
    var albums = 0;
    for (final child in children) {
      if (child.albumType == 2) {
        albums += await walk(child, name);
      } else {
        albums++;
      }
    }
    // Boş klasörleri gösterme (ör. Withings · 0 albüm).
    if (albums > 0) {
      out.add(
        PhoneLibraryChoice(
          id: path.id,
          name: name,
          count: albums,
          isFolder: true,
        ),
      );
    }
    return albums;
  }

  for (final root in roots) {
    await walk(root, '');
  }
  out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return out;
}

/// Seçilen albümün tamamını okur.
Future<FolderPickResult> scanPhoneAlbum({
  required String albumId,
  String? albumName,
  int maxAssets = 8000,
  void Function(String status)? onProgress,
  Set<String>? knownAssetIds,
  Set<String>? needGpsAssetIds,
}) async {
  await _ensurePhoneMediaPermission();
  final album = await _phoneAlbumById(albumId);
  if (album == null) {
    throw StateError('Albüm artık Fotoğraflar’da yok.');
  }
  final label = (albumName ?? album.name).trim();
  return _scanAlbumAssets(
    album,
    folderName: label.isEmpty ? 'Albüm' : label,
    maxAssets: maxAssets,
    onProgress: onProgress,
    knownAssetIds: knownAssetIds,
    needGpsAssetIds: needGpsAssetIds,
  );
}

/// Seçilen Fotoğraflar klasöründeki albümlerin ve alt klasörlerin tamamını okur.
Future<FolderPickResult> scanPhonePhotoFolder({
  required String folderId,
  String? folderName,
  int maxAssets = 8000,
  void Function(String status)? onProgress,
  Set<String>? knownAssetIds,
  Set<String>? needGpsAssetIds,
}) async {
  await _ensurePhoneMediaPermission();
  final folder = await _phonePhotoFolderById(folderId);
  if (folder == null) {
    throw StateError('Klasör artık Fotoğraflar’da yok.');
  }
  final label = (folderName ?? folder.name).trim();
  final folderLabel = label.isEmpty ? 'Klasör' : label;
  final items = <FolderMediaRef>[];
  final seen = <String>{};

  Future<void> collect(AssetPathEntity path) async {
    if (items.length >= maxAssets) return;
    if (path.albumType == 2) {
      final children = await path.getSubPathList();
      for (final child in children) {
        if (items.length >= maxAssets) return;
        await collect(child);
      }
      return;
    }
    final remain = maxAssets - items.length;
    if (remain <= 0) return;
    try {
      final picked = await _scanAlbumAssets(
        path,
        folderName: folderLabel,
        maxAssets: remain,
        onProgress: onProgress,
        knownAssetIds: knownAssetIds,
        needGpsAssetIds: needGpsAssetIds,
      );
      for (final item in picked.items) {
        if (items.length >= maxAssets) break;
        final key = item.relativePath ?? item.name;
        if (seen.add(key)) items.add(item);
      }
    } catch (_) {}
  }

  onProgress?.call('$folderLabel klasörü okunuyor…');
  await collect(folder);
  return FolderPickResult(folderName: folderLabel, items: items);
}

/// Favoriler albümünün tamamı (iOS Smart Album / Android isFavorite).
Future<FolderPickResult> scanFavoritePhoneMedia({
  int maxAssets = 8000,
  void Function(String status)? onProgress,
}) async {
  await _ensurePhoneMediaPermission();
  onProgress?.call('Favoriler aranıyor…');

  final filter = _phoneFilter();
  final paths = await PhotoManager.getAssetPathList(
    type: RequestType.common,
    hasAll: false,
    onlyAll: false,
    filterOption: filter,
  );

  AssetPathEntity? favorites;
  for (final path in paths) {
    if (path.albumTypeEx?.darwin?.subtype ==
        PMDarwinAssetCollectionSubtype.smartAlbumFavorites) {
      favorites = path;
      break;
    }
    final name = path.name.toLowerCase().trim();
    if (name == 'favorites' ||
        name == 'favourites' ||
        name == 'favoriler' ||
        name == 'favorilerim' ||
        name == 'favori' ||
        name.contains('favorite') ||
        name.contains('favourit') ||
        name.contains('favori')) {
      favorites = path;
      break;
    }
  }

  if (favorites != null) {
    return _scanAlbumAssets(
      favorites,
      folderName: 'Favoriler',
      maxAssets: maxAssets,
      onProgress: onProgress,
    );
  }

  // Albüm bulunamazsa: tüm kütüphanede isFavorite bayrağı.
  onProgress?.call('Favori işareti taranıyor…');
  final all = await _allPhotosAlbum();
  if (all == null) {
    return const FolderPickResult(folderName: 'Favoriler', items: []);
  }
  return _scanAlbumAssets(
    all,
    folderName: 'Favoriler',
    maxAssets: maxAssets,
    onProgress: onProgress,
    onlyFavorites: true,
  );
}

FilterOptionGroup _phoneFilter() => FilterOptionGroup(
      imageOption: const FilterOption(
        needTitle: true,
        sizeConstraint: SizeConstraint(ignoreSize: true),
      ),
      videoOption: const FilterOption(
        needTitle: true,
        sizeConstraint: SizeConstraint(ignoreSize: true),
      ),
      orders: [
        const OrderOption(type: OrderOptionType.createDate, asc: false),
      ],
    );

Future<void> _ensurePhoneMediaPermission() async {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
    throw UnsupportedError('Telefon tarama yalnızca Android / iOS uygulamasında.');
  }
  final perm = await PhotoManager.requestPermissionExtend(
    requestOption: const PermissionRequestOption(
      androidPermission: AndroidPermission(
        type: RequestType.common,
        mediaLocation: true,
      ),
    ),
  );
  if (!perm.hasAccess) {
    throw StateError(
      'Medya izni yok. Ayarlar → MediaAtlas → Fotoğraf/Video + medya konumu.',
    );
  }
}

/// Açılış arka plan taraması — izin yoksa sessizce false (diyalog yok).
Future<bool> hasPhoneMediaAccessSilently() async {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return false;
  try {
    final state = await PhotoManager.getPermissionState(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.common,
          mediaLocation: true,
        ),
      ),
    );
    return state.hasAccess;
  } catch (_) {
    return false;
  }
}

Future<AssetPathEntity?> _phoneAlbumById(String albumId) async {
  try {
    final album = await AssetPathEntity.fromId(
      albumId,
      albumType: 1,
      filterOption: _phoneFilter(),
    );
    return album;
  } catch (_) {}
  final paths = await PhotoManager.getAssetPathList(
    type: RequestType.common,
    hasAll: true,
    onlyAll: false,
    filterOption: _phoneFilter(),
  );
  for (final path in paths) {
    if (path.id == albumId && path.albumType == 1) return path;
  }
  return null;
}

Future<AssetPathEntity?> _phonePhotoFolderById(String folderId) async {
  final all = await _allPhotosAlbum();
  if (all == null) return null;
  final roots = await all.getSubPathList();

  Future<AssetPathEntity?> walk(AssetPathEntity path) async {
    if (path.albumType != 2) return null;
    if (path.id == folderId) return path;
    List<AssetPathEntity> children = const [];
    try {
      children = await path.getSubPathList();
    } catch (_) {}
    for (final child in children) {
      final found = await walk(child);
      if (found != null) return found;
    }
    return null;
  }

  for (final root in roots) {
    final found = await walk(root);
    if (found != null) return found;
  }
  return null;
}

Future<AssetPathEntity?> _allPhotosAlbum() async {
  final paths = await PhotoManager.getAssetPathList(
    type: RequestType.common,
    hasAll: true,
    onlyAll: true,
    filterOption: _phoneFilter(),
  );
  if (paths.isEmpty) return null;
  return paths.first;
}

Future<FolderPickResult> _scanAlbumAssets(
  AssetPathEntity album, {
  required String folderName,
  int maxAssets = 8000,
  void Function(String status)? onProgress,
  bool onlyFavorites = false,
  Set<String>? knownAssetIds,
  Set<String>? needGpsAssetIds,
}) async {
  final total = await album.assetCountAsync;
  final end = total > maxAssets ? maxAssets : total;
  onProgress?.call('$folderName: 0/$end…');

  final items = <FolderMediaRef>[];
  var withGps = 0;
  var skippedKnown = 0;
  var gpsRefresh = 0;
  const page = 40;
  for (var start = 0; start < end; start += page) {
    final stop = math.min(start + page, end);
    final assets = await album.getAssetListRange(start: start, end: stop);
    for (final asset in assets) {
      if (asset.type != AssetType.image && asset.type != AssetType.video) {
        continue;
      }
      if (onlyFavorites && !asset.isFavorite) continue;

      final name = await _assetDisplayName(asset);
      final id = asset.id;
      final alreadyKnown = knownAssetIds?.contains(id) ?? false;
      final wantsGps = needGpsAssetIds?.contains(id) ?? false;

      // Bilinen + GPS’i var → listele ama dosya açma (ingest atlayacak).
      if (alreadyKnown && !wantsGps) {
        skippedKnown++;
        items.add(
          FolderMediaRef(
            name: name,
            size: 0,
            relativePath: phoneRelativePath(id),
            lastModified: asset.createDateTime,
            readHead: (_) async => Uint8List(0),
          ),
        );
        continue;
      }

      double? knownLat;
      double? knownLng;
      try {
        final ll = await asset.latlngAsync();
        if (ll != null && isValidGps(ll.latitude, ll.longitude)) {
          knownLat = ll.latitude;
          knownLng = ll.longitude;
          withGps++;
          if (alreadyKnown) gpsRefresh++;
        }
      } catch (_) {}

      // Bilinen ama GPS’siz: MediaStore lat/lng yeter; originFile yok.
      if (alreadyKnown && wantsGps) {
        items.add(
          FolderMediaRef(
            name: name,
            size: 0,
            relativePath: phoneRelativePath(id),
            lastModified: asset.createDateTime,
            knownLat: knownLat,
            knownLng: knownLng,
            readHead: (_) async => Uint8List(0),
          ),
        );
        continue;
      }

      String? localPath;
      var size = 0;
      try {
        final file = await asset.originFile ?? await asset.file;
        if (file != null) {
          localPath = file.path;
          size = await file.length();
        }
      } catch (_) {}

      items.add(
        FolderMediaRef(
          name: name,
          size: size,
          relativePath: phoneRelativePath(id),
          localPath: localPath,
          lastModified: asset.createDateTime,
          knownLat: knownLat,
          knownLng: knownLng,
          readHead: (maxBytes) => _readAssetHead(asset, maxBytes),
        ),
      );
    }
    final hint = skippedKnown > 0 ? ' · $skippedKnown kayıtlı' : '';
    final gpsHint = gpsRefresh > 0 ? ' · $gpsRefresh GPS güncel' : '';
    onProgress?.call(
      '$folderName: ${items.length}/$end · $withGps GPS$hint$gpsHint…',
    );
  }

  return FolderPickResult(
    folderName: folderName,
    items: items,
  );
}

/// Kayıtlı MediaStore id’sinden GPS / dosya başlığı oku (yeniden dene).
Future<({double? lat, double? lng, Uint8List? head})> readPhoneAssetGps({
  required String assetId,
  required bool isPhoto,
  int headLimit = photoHeadBytes,
}) async {
  final deep = await readPhoneAssetGpsDeep(
    assetId: assetId,
    isPhoto: isPhoto,
    headLimit: headLimit,
    tailLimit: 0,
  );
  return (lat: deep.lat, lng: deep.lng, head: deep.head);
}

/// GoPro/DJI yeniden dene: taze dosya yolu + baş + kuyruk.
Future<
    ({
      double? lat,
      double? lng,
      String? path,
      Uint8List? head,
      Uint8List? tail,
    })> readPhoneAssetGpsDeep({
  required String assetId,
  required bool isPhoto,
  int headLimit = photoHeadBytes,
  int tailLimit = 0,
}) async {
  final asset = await AssetEntity.fromId(assetId);
  if (asset == null) {
    return (lat: null, lng: null, path: null, head: null, tail: null);
  }
  double? lat;
  double? lng;
  try {
    final ll = await asset.latlngAsync();
    if (ll != null && isValidGps(ll.latitude, ll.longitude)) {
      lat = ll.latitude;
      lng = ll.longitude;
    }
  } catch (_) {}

  String? path;
  Uint8List? head;
  Uint8List? tail;
  try {
    File? file = await asset.originFile;
    file ??= await asset.file;
    // originFile bazen boş/proxy; file yedek.
    if (file != null) {
      path = file.path;
      var size = await file.length();
      if (size <= 0) {
        final alt = await asset.file;
        if (alt != null && alt.path != file.path) {
          file = alt;
          path = alt.path;
          size = await alt.length();
        }
      }
      if (lat == null || isPhoto || headLimit > 0) {
        final n = math.min(size, headLimit <= 0 ? photoHeadBytes : headLimit);
        if (n > 0) {
          head = await _readFileRange(file, 0, n);
        }
      }
      if (lat == null && !isPhoto && tailLimit > 0 && size > 0) {
        final n = math.min(size, tailLimit);
        if (n > 0 && (head == null || head.length < size)) {
          tail = await _readFileRange(file, size - n, n);
        }
      }
    }
  } catch (_) {}

  return (lat: lat, lng: lng, path: path, head: head, tail: tail);
}

Future<Uint8List> _readFileRange(File file, int start, int length) async {
  if (length <= 0) return Uint8List(0);
  final raf = await file.open();
  try {
    await raf.setPosition(start);
    const chunk = 512 * 1024;
    if (length <= chunk) {
      return await raf.read(length);
    }
    final out = BytesBuilder(copy: false);
    var remaining = length;
    while (remaining > 0) {
      final take = remaining > chunk ? chunk : remaining;
      out.add(await raf.read(take));
      remaining -= take;
      await Future<void>.delayed(Duration.zero);
    }
    return out.takeBytes();
  } finally {
    await raf.close();
  }
}

/// Oynatma: taze dosya yolu veya MediaStore content URI.
Future<String?> phoneAssetPlayableUri(String assetId) async {
  try {
    final asset = await AssetEntity.fromId(assetId);
    if (asset == null) return null;

    // HEVC (DJI/GoPro): dosya yolu ExoPlayer’da daha güvenilir.
    try {
      final file = await asset.originFile ?? await asset.file;
      if (file != null && await file.exists()) {
        final len = await file.length();
        if (len > 4096) return file.path;
      }
    } catch (_) {}

    final url = await asset.getMediaUrl();
    if (url != null && url.isNotEmpty) return url;
  } catch (_) {}
  return null;
}

/// Galeride videoya eşleşen DJI `.SRT` / `.ASS` yan dosyasından GPS.
Future<LatLng?> readPhoneDjiSidecarGps(String videoFileName) async {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return null;
  if (!looksLikeDjiVideoName(videoFileName)) return null;
  if (!await hasPhoneMediaAccessSilently()) return null;

  final videoStem = p.basenameWithoutExtension(videoFileName).toLowerCase();
  if (videoStem.isEmpty) return null;

  try {
    final albums = await PhotoManager.getAssetPathList(
      type: RequestType.all,
      hasAll: true,
      onlyAll: true,
      filterOption: _phoneFilter(),
    );
    if (albums.isEmpty) return null;
    final album = albums.first;
    final total = await album.assetCountAsync;
    final end = math.min(total, 1500);
    const page = 80;
    for (var start = 0; start < end; start += page) {
      final assets = await album.getAssetListRange(
        start: start,
        end: math.min(start + page, end),
      );
      for (final asset in assets) {
        final title = (await _assetDisplayName(asset)).toLowerCase();
        if (!title.endsWith('.srt') &&
            !title.endsWith('.ass') &&
            !title.contains('.srt') &&
            !title.contains('.ass')) {
          continue;
        }
        if (!_djiSidecarMatchesVideo(title, videoStem)) continue;
        final file = await asset.originFile ?? await asset.file;
        if (file == null) continue;
        final bytes = await readLocalTextFileLimited(
          file.path,
          maxBytes: 512 * 1024,
        );
        if (bytes == null || bytes.isEmpty) continue;
        final point = parseDjiSrtGps(String.fromCharCodes(bytes));
        if (point != null) return point;
      }
    }
  } catch (_) {}
  return null;
}

bool _djiSidecarMatchesVideo(String sidecarName, String videoStem) {
  final stem = sidecarName.replaceFirst(RegExp(r'\.[^.]+$'), '');
  if (stem == videoStem) return true;
  if (stem.startsWith(videoStem) || videoStem.startsWith(stem)) return true;
  final prefixLen = math.min(18, math.min(stem.length, videoStem.length));
  if (prefixLen >= 12 &&
      stem.substring(0, prefixLen) == videoStem.substring(0, prefixLen)) {
    return true;
  }
  return false;
}

Future<String> _assetDisplayName(AssetEntity asset) async {
  var title = (asset.title ?? '').trim();
  if (title.isNotEmpty &&
      isMediaName(title) &&
      !title.toLowerCase().startsWith('media_')) {
    return title;
  }
  try {
    final file = await asset.originFile ?? await asset.file;
    if (file != null) {
      final bn = p.basename(file.path);
      if (bn.isNotEmpty && isMediaName(bn)) return bn;
    }
  } catch (_) {}
  return _assetFileNameFallback(asset);
}

String _assetFileNameFallback(AssetEntity asset) {
  var title = (asset.title ?? '').trim();
  if (title.isEmpty) title = 'media_${asset.id}';
  if (isMediaName(title)) return title;
  final ext = asset.type == AssetType.video ? '.mp4' : '.jpg';
  final dot = title.lastIndexOf('.');
  final stem = dot > 0 ? title.substring(0, dot) : title;
  final safe = stem.trim().isEmpty ? 'media_${asset.id}' : stem.trim();
  return '$safe$ext';
}

Future<Uint8List> _readAssetHead(AssetEntity asset, int maxBytes) async {
  final limit = maxBytes <= 0 ? photoHeadBytes : maxBytes;
  try {
    final file = await asset.originFile ?? await asset.file;
    if (file == null) return Uint8List(0);
    final size = await file.length();
    final n = math.min(size, limit);
    if (n <= 0) return Uint8List(0);
    final raf = await file.open();
    try {
      return await raf.read(n);
    } finally {
      await raf.close();
    }
  } catch (_) {
    return Uint8List(0);
  }
}

/// MediaStore / Photos ilk kare (veya küçük kapak) — grid önizleme için.
Future<Uint8List?> phoneAssetThumbnailBytes(
  String assetId, {
  int size = 360,
}) async {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return null;
  try {
    final asset = await AssetEntity.fromId(assetId);
    if (asset == null) return null;
    return await asset.thumbnailDataWithSize(
      ThumbnailSize(size, size),
      quality: 80,
      frame: 0,
    );
  } catch (_) {
    return null;
  }
}
