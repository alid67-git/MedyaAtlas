import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import 'package:path/path.dart' as p;

import '../app_version.dart';
import '../google_oauth_config.dart';
import '../l10n/app_strings.dart';
import '../models/library_media.dart';
import '../models/map_track.dart';
import '../repositories/media_repository.dart';
import '../repositories/track_repository.dart';
import '../services/android_media_scan.dart';
import '../services/app_settings.dart';
import '../services/app_updater.dart';
import '../services/web_reload.dart';
import '../services/cluster.dart';
import '../services/device_location.dart';
import '../services/exif_gps.dart';
import '../services/folder_picker.dart';
import '../services/geo.dart';
import '../services/google_drive_media.dart';
import '../services/host_platform.dart';
import '../services/ios_background_work.dart';
import '../services/ios_scoped_folder.dart';
import '../services/local_fs.dart';
import '../services/media_mime.dart';
import '../services/media_permissions.dart';
import '../services/place_search.dart';
import '../services/search_text.dart';
import '../services/track_file_pick.dart';
import '../services/track_parse.dart';
import '../services/track_media_match.dart';
import '../services/gpmf_gps.dart';
import '../services/video_gps.dart';
import '../services/video_preview.dart';
import '../services/photo_orient.dart';
import '../services/web_media_session.dart';
import '../widgets/cluster_dot.dart';
import '../widgets/drop_host.dart';
import '../widgets/media_viewer.dart';
import '../widgets/photo_map_pin.dart';
import '../widgets/photo_source.dart';
import '../widgets/video_surface.dart';
import '../services/media_groups.dart';
import 'settings_sheets.dart';
import 'package:permission_handler/permission_handler.dart';

const _worldCenter = LatLng(20, 0);

bool get _isDesktop => hostIsDesktop;

/// İz paneli: medya pinlerini nasıl göster.
enum _TrackMediaFilter { all, onTracks, hidden }

enum _PhoneScanKind { entire, album, folder }

class _PendingPhoneScan {
  const _PendingPhoneScan({
    required this.kind,
    this.id,
    this.name,
    this.sourceId,
  });

  final _PhoneScanKind kind;
  final String? id;
  final String? name;
  final String? sourceId;
}

class HomeMapScreen extends StatefulWidget {
  const HomeMapScreen({super.key});

  @override
  State<HomeMapScreen> createState() => _HomeMapScreenState();
}

class _HomeMapScreenState extends State<HomeMapScreen>
    with WidgetsBindingObserver {
  final _map = MapController();
  final _picker = ImagePicker();
  bool _busy = false;
  /// GPS yeniden dene — harita/menü kilitlenmez; bitince rapor.
  bool _gpsBgRunning = false;
  /// Açılış / arka plan telefon taraması.
  bool _autoScanRunning = false;
  var _startupScanDone = false;
  bool _cancel = false;
  bool _dropping = false;
  bool _locating = false;
  bool _sourcesOpen = false;
  bool _tracksOpen = false;
  /// Haritada ismi gösterilen iz — çizgiye/rozete tıklanınca; etiket ekran
  /// içinde tutulur (kenardan taşmaz).
  ({String id, String name, LatLng point})? _trackNameLabel;
  final _trackHitNotifier = ValueNotifier<LayerHitResult<String>?>(null);
  /// Haritada medya: tümü / görünen izlere yakın / gizle.
  _TrackMediaFilter _trackMediaFilter = _TrackMediaFilter.all;
  String? _kindMenu;
  String? _status;
  bool _showMissing = false;
  final _query = '';
  List<PlaceHit> _places = [];
  LocationCluster? _panelCluster;
  /// Bir küme açılıp haritayı ona kilitlemeden ÖNCESİNDE ekranda görünen
  /// medya — önizleyici bunu, kilitlenmiş dar haritayı değil kullanır.
  List<LibraryMedia>? _clusterTapViewportSnapshot;
  /// Aynı şekilde: kümeyi sığdırmadan önceki kamera — önizleme kapanınca
  /// (veya küme paneli hiç açılmadan kapatılırsa) haritayı buraya döndür.
  MapCamera? _clusterTapCameraSnapshot;
  final Set<MediaKind> _kinds = {...MediaKind.values};
  Timer? _mountTimer;

  /// Harita pan/zoom sırasında ısı pinlerini gizle — ANR önlemi.
  /// ValueNotifier: her pan karesinde tetiklenir, bu yüzden tüm ekranı
  /// setState ile yeniden kurmak yerine sadece ısı katmanını saran dar
  /// ValueListenableBuilder'ı günceller.
  final _mapInteracting = ValueNotifier<bool>(false);
  Timer? _mapIdleTimer;

  /// İndirme sırasındaki yüzde (null = belirsiz/henüz bilinmiyor) - alt
  /// banner'da gösterilir (RideAtlas tarzı, harita kilitlenmez).
  double? _updateDownloadProgress;
  var _updateDialogOpen = false;
  /// APK indirme arka planda — harita kilitlenmez.
  bool _updateDownloading = false;
  /// Bu oturumda önerilen / indirilen sürüm — resume’da aynı APK’yı tekrar
  /// önermesin (kurulumdan dönünce eski süreç hâlâ eski appVersion ile çalışır).
  String? _updateHandledVersion;

  /// Tarama sırasında harita pinlerini dondur — ara notifyListeners NaN pin
  /// ile MarkerLayer'ı düşürmesin.
  List<LocationCluster> _mapClusters = const [];

  /// Küme / filtre önbelleği (her build’de O(n²) yeniden kümeleme ANR).
  List<LocationCluster>? _clusterCache;
  int _clusterCacheEpoch = -1;
  int _clusterCacheFilter = 0;
  List<LibraryMedia>? _filteredCache;
  int _filteredCacheEpoch = -1;
  int _filteredCacheFilter = 0;
  List<Marker> _heatMarkerCache = const [];
  List<Marker> _selectedPinCache = const [];
  int _markerCacheClusterLen = -1;
  String? _markerCacheSelectedId;

  int _mapFilterSignature(TrackRepository tracks) => Object.hash(
        Object.hashAll(_kinds.map((k) => k.index)),
        _query,
        _trackMediaFilter.index,
        Object.hashAll([
          for (final t in tracks.tracks) Object.hash(t.id, t.visible),
        ]),
      );

  List<LocationCluster> _safeClusters(MediaRepository repo) {
    try {
      final tracks = context.read<TrackRepository>();
      final epoch = repo.mapEpoch;
      final filter = _mapFilterSignature(tracks);
      final cached = _clusterCache;
      if (cached != null &&
          epoch == _clusterCacheEpoch &&
          filter == _clusterCacheFilter) {
        return cached;
      }
      final built = [
        for (final c in _clustersOf(repo))
          if (c.latitude.isFinite && c.longitude.isFinite) c,
      ];
      _clusterCache = built;
      _clusterCacheEpoch = epoch;
      _clusterCacheFilter = filter;
      _heatMarkerCache = const [];
      _selectedPinCache = const [];
      _markerCacheClusterLen = -1;
      return built;
    } catch (_) {
      return const [];
    }
  }

  void _beginBusy() {
    final repo = context.read<MediaRepository>();
    _mapClusters = _safeClusters(repo);
    _busy = true;
    _cancel = false;
    // iOS: kısa süre başka uygulamaya geçince tarama dursun / öldürülmesin.
    unawaited(IosBackgroundWork.begin(keepScreenOn: true));
  }

  void _endBusy({bool clearPhoneScan = true}) {
    _busy = false;
    if (clearPhoneScan) {
      _pendingPhoneScan = null;
      _resumePhoneScanOnForeground = false;
    }
    unawaited(IosBackgroundWork.end());
    _mapClusters = _safeClusters(context.read<MediaRepository>());
  }

  /// Arka planda kesilen telefon taraması — öne gelince kaldığı yerden.
  var _resumePhoneScanOnForeground = false;
  _PendingPhoneScan? _pendingPhoneScan;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _mountTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || _busy) return;
      context.read<MediaRepository>().refreshMountStates();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForUpdates();
      context.read<MediaRepository>().refreshMountStates();
      // UI otursun; izin varsa hafif telefon taraması (yalnızca yeni medya).
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (mounted) _startupPhoneRescan();
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_busy && _pendingPhoneScan != null) {
        _resumePhoneScanOnForeground = true;
        unawaited(IosBackgroundWork.begin());
      }
      return;
    }
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<MediaRepository>().refreshMountStates();
      // Her resume’da sürüm kontrolü YAPMA: güncelle / kurulum ekranından
      // dönünce eski süreç aynı «1.0.91» uyarısını defalarca açıyordu.
      if (_resumePhoneScanOnForeground && !_busy && !_cancel) {
        final pending = _pendingPhoneScan;
        _resumePhoneScanOnForeground = false;
        if (pending != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _busy) return;
            setState(() => _status = 'Tarama kaldığı yerden sürüyor…');
            unawaited(_continuePendingPhoneScan(pending));
          });
        }
      }
    }
  }

  Future<void> _continuePendingPhoneScan(_PendingPhoneScan pending) async {
    switch (pending.kind) {
      case _PhoneScanKind.entire:
        await _importEntirePhone();
      case _PhoneScanKind.album:
        await _importPhoneAlbum(
          albumId: pending.id,
          albumName: pending.name,
          sourceId: pending.sourceId,
        );
      case _PhoneScanKind.folder:
        await _importPhonePhotoFolder(
          folderId: pending.id,
          folderName: pending.name,
          sourceId: pending.sourceId,
        );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(IosBackgroundWork.end());
    _mountTimer?.cancel();
    _mapIdleTimer?.cancel();
    _trackHitNotifier.dispose();
    _mapInteracting.dispose();
    super.dispose();
  }

  Future<void> _checkForUpdates({bool manual = false}) async {
    if (!supportsInAppUpdate) {
      if (manual && mounted) {
        setState(() => _status = 'Bu platformda uygulama içi güncelleme yok.');
      }
      return;
    }
    if (_updateDownloading || _updateDialogOpen) {
      if (manual && mounted) {
        setState(() => _status = 'Güncelleme zaten sürüyor…');
      }
      return;
    }
    if (manual && mounted) {
      setState(() => _status = 'Güncelleme kontrol ediliyor…');
    }
    final info = await fetchLatestRelease();
    if (!mounted) return;
    if (info == null) {
      if (manual) setState(() => _status = 'Sürüm kontrolü başarısız (ağ).');
      return;
    }
    if (!info.isNewer) {
      // Günceliz — önceki «önerildi» bayrağını temizle.
      _updateHandledVersion = null;
      if (manual) {
        setState(() => _status = 'Güncelsiniz: v$appVersion');
      }
      return;
    }
    // Aynı hedef sürüm bu oturumda zaten önerildi / indirildi — spam yok.
    // Elle kontrol yine göstersin.
    if (!manual && _updateHandledVersion == info.latestVersion) {
      return;
    }
    if (manual) {
      await _promptUpdate(info);
    } else {
      // Otomatik (açılıştaki) kontrol artık hiç sormuyor - bulunca direkt
      // indirip uyguluyor. Elle "Güncellemeleri kontrol et" hâlâ soruyor.
      // Android'de kurulum anında Android'in kendi kurulum ekranı yine de
      // çıkar - bunu hiçbir uygulama atlayamaz, tek "onay" adımı artık bu.
      _updateHandledVersion = info.latestVersion;
      await _downloadUpdate(info);
    }
  }

  /// Elle kontrolde sorulan tek seferlik soru: "Güncelleme var" +
  /// Sonra/Güncelle. Kabul edilirse indirme arka planda sürer,
  /// [_updateDownloadProgress] üzerinden alt bannerda gösterilir — harita
  /// hiçbir zaman kilitlenmez.
  Future<void> _promptUpdate(AppUpdateInfo info) async {
    if (!mounted || _updateDialogOpen) return;
    if (_updateHandledVersion == info.latestVersion) return;
    _updateDialogOpen = true;
    try {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Güncelleme var'),
          content: Text(info.dialogBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Sonra'),
            ),
            FilledButton(
              onPressed: () async {
                if (info.platform == UpdatePlatform.web) {
                  Navigator.pop(ctx, false);
                  _updateHandledVersion = info.latestVersion;
                  await reloadWebApp();
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: Text(
                info.platform == UpdatePlatform.web ? 'Yenile' : 'Güncelle',
              ),
            ),
          ],
        ),
      );
      // Sonra / Güncelle fark etmez — aynı sürümü tekrar önerme.
      _updateHandledVersion = info.latestVersion;
      if (go == true && mounted) {
        await _downloadUpdate(info);
      }
    } finally {
      _updateDialogOpen = false;
    }
  }

  Future<void> _downloadUpdate(AppUpdateInfo info) async {
    if (info.platform == UpdatePlatform.web) {
      setState(() => _status = 'Sayfa yenileniyor…');
      final err = await downloadAndApplyUpdate(info);
      if (!mounted) return;
      if (err != null) setState(() => _status = err);
      return;
    }

    if (_updateDownloading) return;

    if (info.platform == UpdatePlatform.android) {
      final installPerm = await Permission.requestInstallPackages.request();
      if (!installPerm.isGranted) {
        if (!mounted) return;
        setState(
          () => _status =
              'Kurulum izni gerekli: Ayarlar → Bilinmeyen uygulamaları yükle.',
        );
        await openAppSettings();
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      _updateDownloading = true;
      _updateDownloadProgress = 0;
    });
    _updateHandledVersion = info.latestVersion;
    var lastPct = -1;
    try {
      final err = await downloadAndApplyUpdate(
        info,
        onProgress: (p) {
          final pct = (p * 100).floor();
          if (pct == lastPct) return;
          if (lastPct >= 0 && pct < 100 && pct - lastPct < 2) return;
          lastPct = pct;
          if (!mounted) return;
          setState(() => _updateDownloadProgress = p);
        },
      );
      if (!mounted) return;
      setState(() {
        if (err != null) {
          _status = err;
        } else if (info.platform == UpdatePlatform.android) {
          _status = 'Kurulum ekranı açıldı.';
        } else if (info.platform == UpdatePlatform.windows) {
          _status = 'Yeni sürüm açılıyor…';
        }
      });
    } finally {
      if (mounted) {
        setState(() {
          _updateDownloading = false;
          _updateDownloadProgress = null;
        });
      }
    }
  }

  Future<bool> _ensureAndroidMediaAccess() async {
    final result = await ensureAndroidMediaAccess();
    if (!result.ok) {
      if (mounted) {
        setState(() => _status = result.message);
      }
      return false;
    }
    return true;
  }

  Future<void> _importEntirePhone() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      setState(
        () => _status =
            'Tüm telefon tarama yalnızca Android / iOS uygulamasında.',
      );
      return;
    }
    if (!await _ensureAndroidMediaAccess()) return;
    final repo = context.read<MediaRepository>();
    _pendingPhoneScan = const _PendingPhoneScan(kind: _PhoneScanKind.entire);
    setState(() {
      _beginBusy();
      _status = 'Telefon taranıyor…';
    });
    try {
      final knownIds = <String>{};
      final needGpsIds = <String>{};
      for (final m in repo.items) {
        final id = phoneAssetIdFromRelativePath(m.relativePath);
        if (id == null) continue;
        knownIds.add(id);
        if (!m.hasLocation) needGpsIds.add(id);
      }
      final picked = await scanEntirePhoneMedia(
        knownAssetIds: knownIds.isEmpty ? null : knownIds,
        needGpsAssetIds: needGpsIds.isEmpty ? null : needGpsIds,
        onProgress: (s) {
          if (mounted && !_cancel) setState(() => _status = s);
        },
      );
      if (!mounted) return;
      if (picked.items.isEmpty) {
        setState(() {
          _endBusy();
          _status = 'Telefonda foto/video bulunamadı.';
        });
        return;
      }
      if (_cancel) {
        setState(() {
          _endBusy();
          _status = 'Tarama iptal edildi.';
        });
        return;
      }
      await _ingestPick(
        picked,
        alreadyBusy: true,
        bulkMode: true,
        preferSourceId: phoneSourceId,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _endBusy();
        _status = 'Telefon tarama: $e';
      });
    }
  }

  Future<PhoneLibraryChoice?> _pickPhoneLibraryChoice({
    required String title,
    required Future<List<PhoneLibraryChoice>> Function() load,
    required String emptyText,
    required String countLabel,
  }) async {
    setState(() {
      _beginBusy();
      _status = '$title listeleniyor…';
    });
    List<PhoneLibraryChoice> choices;
    try {
      choices = await load();
    } catch (e) {
      if (!mounted) return null;
      setState(() {
        _endBusy();
        _status = '$title: $e';
      });
      return null;
    }
    if (!mounted) return null;
    setState(_endBusy);
    if (choices.isEmpty) {
      setState(() => _status = emptyText);
      return null;
    }
    return showModalBottomSheet<PhoneLibraryChoice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final height = MediaQuery.sizeOf(ctx).height * 0.72;
        return SafeArea(
          child: SizedBox(
            height: height,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: choices.length,
                    itemBuilder: (context, index) {
                      final choice = choices[index];
                      return ListTile(
                        leading: Icon(
                          choice.isFolder
                              ? Icons.folder_outlined
                              : Icons.photo_album_outlined,
                        ),
                        title: Text(choice.name),
                        subtitle: Text('${choice.count} $countLabel'),
                        onTap: () => Navigator.of(ctx).pop(choice),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _importPhoneAlbum({
    String? albumId,
    String? albumName,
    String? sourceId,
  }) async {
    if (!hostIsIOS) {
      setState(() => _status = 'Albümün tamamı iPhone uygulamasında okunur.');
      return;
    }
    if (!await _ensureAndroidMediaAccess()) return;
    var id = albumId;
    var name = albumName;
    if (id == null) {
      final choice = await _pickPhoneLibraryChoice(
        title: 'Albümler',
        load: listPhoneAlbums,
        emptyText: 'Fotoğraflar’da albüm bulunamadı.',
        countLabel: 'medya',
      );
      if (choice == null || !mounted) return;
      id = choice.id;
      name = choice.name;
    }
    final preferId = sourceId ?? phoneAlbumSourceId(id);
    _pendingPhoneScan = _PendingPhoneScan(
      kind: _PhoneScanKind.album,
      id: id,
      name: name,
      sourceId: preferId,
    );
    setState(() {
      _beginBusy();
      _status = '"${name ?? 'Albüm'}" okunuyor…';
    });
    try {
      final knownIds = <String>{};
      final needGpsIds = <String>{};
      if (!mounted) return;
      final repo = context.read<MediaRepository>();
      for (final m in repo.items) {
        if (m.sourceId != preferId) continue;
        final assetId = phoneAssetIdFromRelativePath(m.relativePath);
        if (assetId == null) continue;
        knownIds.add(assetId);
        if (!m.hasLocation) needGpsIds.add(assetId);
      }
      final picked = await scanPhoneAlbum(
        albumId: id,
        albumName: name,
        knownAssetIds: knownIds.isEmpty ? null : knownIds,
        needGpsAssetIds: needGpsIds.isEmpty ? null : needGpsIds,
        onProgress: (s) {
          if (mounted && !_cancel) setState(() => _status = s);
        },
      );
      if (!mounted) return;
      if (_cancel) {
        setState(() {
          _endBusy();
          _status = 'Tarama iptal edildi.';
        });
        return;
      }
      await _ingestPick(
        picked,
        alreadyBusy: true,
        bulkMode: true,
        preferSourceId: preferId,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _endBusy();
        _status = 'Albüm: $e';
      });
    }
  }

  Future<void> _importPhonePhotoFolder({
    String? folderId,
    String? folderName,
    String? sourceId,
  }) async {
    if (!hostIsIOS) {
      setState(
        () => _status = 'Fotoğraf klasörünün tamamı iPhone uygulamasında okunur.',
      );
      return;
    }
    if (!await _ensureAndroidMediaAccess()) return;
    var id = folderId;
    var name = folderName;
    if (id == null) {
      final choice = await _pickPhoneLibraryChoice(
        title: 'Fotoğraf klasörleri',
        load: listPhonePhotoFolders,
        emptyText:
            'Fotoğraflar’da albüm içeren klasör yok. '
            'Tüm kütüphane için «Tüm fotoğraflar» veya «Albümler» kullanın.',
        countLabel: 'albüm',
      );
      if (choice == null || !mounted) return;
      id = choice.id;
      name = choice.name;
    }
    final preferId = sourceId ?? phonePhotoFolderSourceId(id);
    _pendingPhoneScan = _PendingPhoneScan(
      kind: _PhoneScanKind.folder,
      id: id,
      name: name,
      sourceId: preferId,
    );
    setState(() {
      _beginBusy();
      _status = '"${name ?? 'Klasör'}" okunuyor…';
    });
    try {
      final knownIds = <String>{};
      final needGpsIds = <String>{};
      if (!mounted) return;
      final repo = context.read<MediaRepository>();
      for (final m in repo.items) {
        if (m.sourceId != preferId) continue;
        final assetId = phoneAssetIdFromRelativePath(m.relativePath);
        if (assetId == null) continue;
        knownIds.add(assetId);
        if (!m.hasLocation) needGpsIds.add(assetId);
      }
      final picked = await scanPhonePhotoFolder(
        folderId: id,
        folderName: name,
        knownAssetIds: knownIds.isEmpty ? null : knownIds,
        needGpsAssetIds: needGpsIds.isEmpty ? null : needGpsIds,
        onProgress: (s) {
          if (mounted && !_cancel) setState(() => _status = s);
        },
      );
      if (!mounted) return;
      if (_cancel) {
        setState(() {
          _endBusy();
          _status = 'Tarama iptal edildi.';
        });
        return;
      }
      await _ingestPick(
        picked,
        alreadyBusy: true,
        bulkMode: true,
        preferSourceId: preferId,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _endBusy();
        _status = 'Fotoğraf klasörü: $e';
      });
    }
  }

  Future<void> _importFavorites() async {
    if (kIsWeb) {
      // Diyalog / await YOK — Safari kullanıcı jestini kırıp dosyaları yutuyor.
      // Tip: çoklu seç moduna gir (videoyu oynatmadan işaretle).
      if (mounted) {
        setState(
          () => _status =
              'Favoriler: sağ üst «Seç» → işaretle (videoya dokun = seç) → Ekle',
        );
      }
      await _importWebPickedMedia(sourceLabel: 'Favoriler');
      return;
    }

    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      setState(
        () => _status = 'Favoriler yalnızca Android / iOS uygulamasında.',
      );
      return;
    }
    if (!await _ensureAndroidMediaAccess()) return;
    setState(() {
      _beginBusy();
      _status = 'Favoriler ekleniyor…';
    });
    try {
      final picked = await scanFavoritePhoneMedia(
        onProgress: (s) {
          if (mounted && !_cancel) setState(() => _status = s);
        },
      );
      if (!mounted) return;
      if (picked.items.isEmpty) {
        setState(() {
          _endBusy();
          _status = 'Favori medya bulunamadı.';
        });
        return;
      }
      await _ingestPick(
        picked,
        alreadyBusy: true,
        bulkMode: true,
        preferSourceId: favoritesSourceId,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _endBusy();
        _status = 'Favoriler: $e';
      });
    }
  }

  /// Web galeri/favori: HTML file input (DOM’da). image_picker Safari’de boş döner.
  Future<void> _importWebPickedMedia({required String sourceLabel}) async {
    // input.click() bu çağrı zincirinde ilk await’ten önce olmalı.
    final future = pickMultipleMediaFiles();
    if (mounted) {
      setState(() {
        _beginBusy();
        _status ??= '$sourceLabel seçiliyor…';
      });
    }
    FolderPickResult? picked;
    try {
      picked = await future;
      if (!mounted) return;
      if (picked == null || picked.items.isEmpty) {
        setState(() {
          _endBusy();
          _status =
              'Medya gelmedi. Sağ üst «Seç» → işaretle → «Ekle» (videoyu açmadan).';
        });
        return;
      }
      final repo = context.read<MediaRepository>();
      final source = await repo.ensureSource(
        id: sourceLabel == 'Favoriler' ? 'favorites_web' : gallerySourceId,
        label: sourceLabel,
      );
      final items = picked.items;
      if (mounted) {
        setState(
          () => _status = '$sourceLabel: ${items.length} medya ekleniyor…',
        );
      }
      // Hızlı yol: dosya içeriği okunmaz — yalnızca indeks + blob.
      final added = await _ingestWebQuick(items, source: source);
      if (!mounted) return;
      setState(() {
        _endBusy();
        _kinds.addAll(MediaKind.values);
        _status = '"${source.label}": $added medya eklendi';
      });
      _fitVisible();
      // Otomatik GPS/head okuma yok — yavaşlatır. Kullanıcı “yeniden dene”.
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _endBusy();
        _status = '$sourceLabel: $e';
      });
    }
  }

  /// Web: OK sonrası anında indeksle (head/GPS/önizleme çıkarımı yok).
  /// Blob URL pin için yeterli; GPS sonra «Yeniden dene».
  Future<int> _ingestWebQuick(
    List<FolderMediaRef> files, {
    required MediaSource source,
  }) async {
    final repo = context.read<MediaRepository>();
    // findByIndex O(n) — büyük klasörde O(n²) olmasın diye kaynak indeksi.
    final byKey = <String, LibraryMedia>{};
    for (final m in repo.items) {
      if (m.sourceId != source.id) continue;
      byKey['${m.relativePath}|${m.sizeBytes}'] = m;
    }
    var added = 0;
    final total = files.length;
    for (var i = 0; i < total; i++) {
      if (_cancel) break;
      final file = files[i];
      final phoneLib = _isPhoneBulkSource(source);
      final kind =
          detectKind(file.name, phoneLibrary: phoneLib) ??
          (file.isVideo ? MediaKind.video : MediaKind.photo);
      final rel = file.relativePath ?? file.name;
      final key = '$rel|${file.size}';
      try {
        final existing = byKey[key];
        if (existing != null) {
          if (file.localPath != null &&
              file.localPath!.isNotEmpty &&
              existing.localPath != file.localPath) {
            await repo.updateLocalPath(
              id: existing.id,
              localPath: file.localPath,
              persist: false,
            );
          }
          added++;
        } else {
          final created = await repo.add(
            name: file.name,
            kind: kind,
            sourceId: source.id,
            relativePath: rel,
            localPath: file.localPath,
            sizeBytes: file.size,
            takenAt: file.lastModified,
            persist: false,
            notify: false,
          );
          byKey[key] = created;
          added++;
        }
      } catch (_) {}
      // Sık nefes — büyük klasörde durum + İptal.
      if (i % 4 == 3 || i == total - 1) {
        await Future<void>.delayed(Duration.zero);
        if (mounted && !_cancel) {
          setState(
            () => _status =
                '${source.label}: ${i + 1}/$total hızlı ekleniyor (önizleme=blob, GPS yok)…',
          );
        }
      }
    }
    await repo.flush(notify: true);
    return added;
  }

  Future<void> _importGallery() async {
    if (kIsWeb) {
      if (mounted) {
        setState(
          () => _status =
              'Sağ üst «Seç» → foto/videoyu işaretle (oynatma yok) → Ekle',
        );
      }
      await _importWebPickedMedia(sourceLabel: 'Galeri');
      return;
    }
    if (!await _ensureAndroidMediaAccess()) return;
    setState(() {
      _beginBusy();
      _status = null;
    });
    try {
      final files = await _picker.pickMultipleMedia();
      if (!mounted) return;
      if (files.isEmpty) {
        setState(() {
          _endBusy();
          _status = 'Medya seçilmedi.';
        });
        return;
      }
      final refs = <FolderMediaRef>[];
      final trackFiles = <PickedTrackFile>[];
      var skippedNonMedia = 0;
      for (final file in files) {
        final name = file.name;
        if (isTrackFileName(name)) {
          try {
            final bytes = await file.readAsBytes();
            if (isAcceptableTrackFile(name: name, bytes: bytes)) {
              trackFiles.add(PickedTrackFile(name: name, bytes: bytes));
              continue;
            }
          } catch (_) {}
          skippedNonMedia++;
          continue;
        }
        if (!isMediaName(name)) {
          skippedNonMedia++;
          continue;
        }
        final size = await file.length();
        final path = file.path.isEmpty ? null : file.path;
        refs.add(
          FolderMediaRef(
            name: name,
            size: size,
            relativePath: name,
            localPath: path,
            readHead: (maxBytes) async {
              final end = size < maxBytes ? size : maxBytes;
              final builder = BytesBuilder(copy: false);
              await for (final chunk in file.openRead(0, end)) {
                builder.add(chunk);
              }
              return builder.takeBytes();
            },
          ),
        );
      }
      if (!mounted) return;
      if (trackFiles.isNotEmpty) {
        // GPX/KML yanlışlıkla Galeri’den seçildi → iz olarak ekle.
        await _addPickedTracks(
          TrackPickResult(files: trackFiles),
          alreadyMenusClosed: true,
        );
      }
      if (!mounted) return;
      if (refs.isEmpty) {
        setState(() {
          if (trackFiles.isEmpty && skippedNonMedia > 0) {
            _status =
                'Galeriye foto/video seçin (GPX için İzler / Dosyalar). '
                '$skippedNonMedia dosya atlandı.';
          } else if (trackFiles.isEmpty) {
            _status = 'Medya seçilmedi.';
          }
          // trackFiles: durum _addPickedTracks’ta.
        });
        return;
      }
      final repo = context.read<MediaRepository>();
      final source = await repo.ensureSource(
        id: gallerySourceId,
        label: 'Galeri',
      );
      await _ingest(refs, source: source);
      if (mounted && skippedNonMedia > 0) {
        setState(
          () => _status =
              '${_status ?? ''} · $skippedNonMedia GPX/diğer atlandı (İzler menüsü)',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Galeri açılamadı: $e');
    } finally {
      if (mounted) setState(_endBusy);
    }
  }

  Future<void> _importGoogleDrive() async {
    if (hostIsAndroid && !hasGoogleServerClientId) {
      setState(() => _status = googleDriveConfigHelp);
      return;
    }
    setState(() {
      _beginBusy();
      _status = 'Google Drive’a bağlanılıyor…';
    });
    GoogleDriveSession? session;
    try {
      session = await connectGoogleDrive();
      if (!mounted) return;
      setState(
        () => _status = 'Drive: ${session!.email} — medya listeleniyor…',
      );
      final picked = await listDriveMedia(
        session,
        onProgress: (s) {
          if (mounted) setState(() => _status = s);
        },
      );
      if (!mounted) return;
      if (picked.items.isEmpty) {
        setState(
          () => _status =
              'Drive’da foto/video yok. '
              'Google Fotoğraflar için «Tüm telefon» kullanın.',
        );
        return;
      }
      final repo = context.read<MediaRepository>();
      final source = await repo.ensureSource(label: picked.folderName);
      await _ingest(picked.items, source: source);
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = _googleDriveErrorMessage(e));
    } finally {
      session?.close();
      if (mounted) setState(_endBusy);
    }
  }

  String _googleDriveErrorMessage(Object e) {
    final msg = '$e';
    final lower = msg.toLowerCase();
    if (lower.contains('serverclientid') ||
        lower.contains('clientconfiguration') ||
        msg.contains(googleDriveConfigHelp) ||
        (!hasGoogleServerClientId && hostIsAndroid)) {
      return googleDriveConfigHelp;
    }
    if (msg.contains('10') || lower.contains('apiexception')) {
      return 'Google oturum açılamadı. Android OAuth istemcisine '
          'SHA-1 ekleyin ve Drive API’yi açın (GOOGLE_DRIVE.md).';
    }
    return 'Google Drive: $e';
  }

  Future<void> _importFolder() async {
    if (!await _ensureAndroidMediaAccess()) return;
    FolderPickResult? picked;
    try {
      // Safari/iPhone: input.click() ilk await/setState’ten önce olmalı
      // (Dosyalar / harici disk klasör seçicisi jesti kırılmasın).
      void onFolderProgress(int n, String msg) {
        if (!mounted || _cancel) return;
        setState(() {
          _status = msg.isNotEmpty
              ? msg
              : 'Klasör taranıyor… $n medya';
        });
      }

      final Future<FolderPickResult?> pickFuture;
      if (kIsWeb) {
        pickFuture = pickMediaFolder(
          onProgress: onFolderProgress,
          isCancelled: () => _cancel,
        );
        if (mounted) {
          setState(() {
            _beginBusy();
            _status = hostIsAppleWeb
                ? '1/3 Dosyalar: DCIM veya GoPro klasörü seçin (tüm disk kökü değil)'
                : 'Klasör listeleniyor…';
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _beginBusy();
            _status = hostIsIOS
                ? 'Dosyalar: harici diskte DCIM / GoPro klasörü seçin…'
                : 'Klasör listeleniyor…';
          });
        }
        pickFuture = pickMediaFolder(
          onProgress: onFolderProgress,
          isCancelled: () => _cancel,
        );
      }
      picked = await pickFuture;
      // İptal Completer’ı hemen null döndürür — burada bitir.
      if (_cancel && mounted) {
        setState(() {
          _endBusy();
          _status = 'Tarama iptal edildi.';
        });
        return;
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _endBusy();
        _status = 'Klasör açılamadı: $e';
      });
      return;
    } finally {
      // İptal / boş sonuçta scope’u bırak; medya varsa ingest bitince bırakılır.
      if (hostIsIOS &&
          (picked == null || !picked.hasAnything || _cancel)) {
        await IosScopedFolder.release();
      }
    }
    if (!mounted) {
      if (hostIsIOS) await IosScopedFolder.release();
      return;
    }
    if (picked == null) {
      setState(() {
        _endBusy();
        if (hostIsAppleWeb || hostIsIOS) {
          _status =
              'Klasör seçilmedi / iptal. İpucu: tüm disk kökü değil, '
              'DCIM veya GoPro alt klasörünü seçin.';
        }
      });
      return;
    }
    if (!picked.hasAnything) {
      setState(() {
        _endBusy();
        _status = hostIsIOS
            ? 'Klasörde medya yok / okunamadı. Browse → harici disk → '
                'DCIM seçin; veya «MP4/foto seç» ile dosya seçin.'
            : 'Klasörde foto/video veya GPX/KML bulunamadı.';
      });
      return;
    }

    // Pick bitti — menüyü şimdi kapat (Safari jesti bozulmasın diye önce değil).
    if (mounted) {
      setState(() {
        _sourcesOpen = false;
        _kindMenu = null;
        _tracksOpen = false;
        _status =
            '2/3 ${picked!.items.length} medya · ${picked.trackFiles.length} iz — hızlı ekleniyor…';
      });
    }

    final tracks = picked.trackFiles;
    if (_cancel) {
      if (mounted) {
        setState(() {
          _endBusy();
          _status = 'Tarama iptal edildi.';
        });
      }
      if (hostIsIOS) await IosScopedFolder.release();
      return;
    }
    try {
      if (picked.items.isNotEmpty) {
        if (kIsWeb) {
          // Web klasör: Galeri gibi — dosya içeriği / GPS / önizleme çıkarımı YOK.
          // Blob URL yeterli; harita pin’i tarayıcıda küçültülmüş gösterir.
          // (Eski _ingestPick her dosyada head okuyordu → 750GB klasörde dakikalar.)
          final repo = context.read<MediaRepository>();
          final source = await repo.ensureSource(
            id: 'folder_web_${picked.folderName}',
            label: picked.folderName,
          );
          if (!mounted || _cancel) {
            if (mounted) {
              setState(() {
                _endBusy();
                _status = 'Tarama iptal edildi.';
              });
            }
            return;
          }
          final added = await _ingestWebQuick(picked.items, source: source);
          if (!mounted) return;
          setState(() {
            _endBusy();
            _kinds.addAll(MediaKind.values);
            _status =
                '"${source.label}": $added medya eklendi (hızlı — GPS için Yeniden dene)';
          });
          _fitVisible();
        } else {
          await _ingestPick(picked, alreadyBusy: true);
        }
      } else if (mounted) {
        setState(_endBusy);
      }
      if (!mounted || _cancel) return;
      if (tracks.isNotEmpty) {
        await _addPickedTracks(
          TrackPickResult(files: tracks),
          alreadyMenusClosed: true,
        );
      }
    } finally {
      if (hostIsIOS) await IosScopedFolder.release();
    }
  }

  /// iOS Dosyalar / HDD: klasör yerine tek tek (çoklu) MP4·foto seç — yedek yol.
  Future<void> _importMultipleMediaFiles() async {
    FolderPickResult? picked;
    try {
      if (mounted) {
        setState(() {
          _beginBusy();
          _status = 'Dosyalar’dan MP4 / foto seçin…';
        });
      }
      picked = await pickMultipleMediaFiles();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _endBusy();
        _status = 'Dosya seçilemedi: $e';
      });
      return;
    }
    if (!mounted) return;
    if (picked == null) {
      setState(_endBusy);
      return;
    }
    if (!picked.hasAnything) {
      setState(() {
        _endBusy();
        _status = 'Seçilenlerde foto/video yok.';
      });
      return;
    }
    if (mounted) {
      setState(() {
        _sourcesOpen = false;
        _kindMenu = null;
        _tracksOpen = false;
      });
    }
    await _ingestPick(picked, alreadyBusy: true);
  }

  Future<void> _importTracks() async {
    // setState/_closeMenus BEFORE pick breaks Safari (user-gesture + input removed).
    TrackPickResult? picked;
    try {
      picked = await pickTrackFiles();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _closeMenus();
        _status = e is StateError
            ? e.message
            : 'Dosya seçici: $e';
      });
      return;
    }
    if (!mounted) return;
    if (picked == null) {
      setState(() {
        _sourcesOpen = false;
        _kindMenu = null;
        _tracksOpen = false;
      });
      return;
    }
    if (picked.isEmpty) {
      setState(() {
        _sourcesOpen = false;
        _kindMenu = null;
        _tracksOpen = true;
        if (picked!.skippedTooLarge > 0) {
          _status =
              'Dosya çok büyük (üst sınır ~${trackFileMaxBytes ~/ (1024 * 1024)} MB).';
        } else if (picked.skippedUnreadable > 0) {
          _status =
              'Dosya okunamadı (büyük GPX telefonda bellek sınırına takılabilir).';
        } else if (picked.skippedWrongType > 0) {
          _status = trackWrongTypeMessage(
            count: picked.skippedWrongType,
            sawMedia: picked.skippedSawMedia,
          );
        } else {
          _status = 'İz seçilmedi.';
        }
      });
      return;
    }

    await _addPickedTracks(picked);
  }

  /// GPX/KML ekle — İzler menüsü veya Galeri’den yanlışlıkla seçilen izler.
  Future<void> _addPickedTracks(
    TrackPickResult picked, {
    bool alreadyMenusClosed = false,
  }) async {
    final tracksRepo = context.read<TrackRepository>();
    if (!alreadyMenusClosed) {
      setState(() {
        _sourcesOpen = false;
        _kindMenu = null;
        _tracksOpen = false;
        _showMissing = false;
        _panelCluster = null;
        _status = 'İzler ekleniyor: 0/${picked.files.length}…';
      });
    } else if (mounted) {
      setState(
        () => _status = 'İzler ekleniyor: 0/${picked.files.length}…',
      );
    }

    var added = 0;
    var dup = 0;
    var failed = 0;
    final total = picked.files.length;
    try {
      for (var i = 0; i < picked.files.length; i++) {
        if (!mounted) return;
        final file = picked.files[i];
        if (mounted) {
          setState(
            () => _status =
                'İz okunuyor ${i + 1}/$total: ${file.name}…',
          );
        }
        // Ağır parse UI’yi kilitlemesin.
        final track = await compute(
          parseTrackIsolate,
          <String, Object>{
            'fileName': file.name,
            'bytes': file.bytes,
          },
        );
        if (track == null) {
          failed++;
          continue;
        }
        final isNew = await tracksRepo.addIfNew(track);
        if (!isNew) {
          dup++;
          if (mounted) {
            setState(() => _status = 'Bu rota zaten var: ${track.name}');
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          continue;
        }
        added++;
        if (mounted) {
          setState(
            () => _status =
                'İz eklendi $added/$total: ${track.name}',
          );
          // İlk izde haritayı sığdır; sonrakiler çizgi olarak birikir.
          if (added == 1 || i == picked.files.length - 1) {
            _fitVisible(includeTracks: true);
          }
        }
        await Future<void>.delayed(Duration.zero);
      }
      if (!mounted) return;
      final skipHint = picked.skippedTotal > 0
          ? ' · ${picked.skippedTotal} atlandı'
          : '';
      final dupHint = dup > 0 ? ' · $dup zaten vardı' : '';
      final failHint = failed > 0 ? ' · $failed okunamadı' : '';
      setState(() {
        if (added == 0 && dup > 0 && failed == 0) {
          _status = 'Seçilen rotalar zaten yüklü$dupHint$skipHint';
        } else if (added == 0) {
          _status =
              'Geçerli yeni iz yok$failHint$dupHint$skipHint';
        } else {
          _status =
              '$added iz eklendi$failHint$dupHint$skipHint';
        }
      });
      if (added > 0) _fitVisible(includeTracks: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'İz yükleme: $e');
    }
  }

  Future<void> _ingestPick(
    FolderPickResult result, {
    bool alreadyBusy = false,
    bool? bulkMode,
    String? preferSourceId,
    bool background = false,
    bool showSummaryWhenEmpty = true,
  }) async {
    if (result.items.isEmpty) {
      setState(() {
        if (alreadyBusy) _endBusy();
        _status = '"${result.folderName}" içinde foto/video bulunamadı.';
      });
      return;
    }
    final videoCount = result.items.where((f) => f.isVideo).length;
    final photoCount = result.items.length - videoCount;
    final bulk = bulkMode ?? result.rootPath != null;
    setState(() {
      if (!alreadyBusy && !background) _beginBusy();
      if (background) {
        _autoScanRunning = true;
        _mapClusters = _safeClusters(context.read<MediaRepository>());
        _status = 'Arka planda telefon taranıyor…';
      } else {
        _status =
            '"${result.folderName}" okunuyor… ($photoCount foto · $videoCount video)'
            '${bulk ? ' · hızlı tarama' : ''}';
      }
    });
    String? phoneSummary;
    String phoneTitle = result.folderName;
    var phoneLocated = const <LibraryMedia>[];
    var phoneMissing = const <LibraryMedia>[];
    try {
      final repo = context.read<MediaRepository>();
      final stableId = preferSourceId ??
          (isPhoneAllSourceLabel(result.folderName)
              ? phoneSourceId
              : result.folderName == 'Galeri'
                  ? gallerySourceId
                  : (result.folderName == 'Favoriler' ? favoritesSourceId : null));
      final source = await repo.ensureSource(
        id: stableId,
        label: result.folderName,
        rootPath: result.rootPath,
      );
      phoneTitle = source.label;
      if (_cancel) {
        if (mounted) {
          setState(() => _status = 'Tarama iptal edildi.');
        }
        return;
      }
      var items = result.items;
      if (bulk) {
        final fresh = <FolderMediaRef>[];
        var skippedKnown = 0;
        var gpsFilled = 0;
        for (final f in items) {
          final rel = f.relativePath ?? f.name;
          final existing = repo.findByIndex(
            sourceId: source.id,
            relativePath: rel,
            size: f.size,
          );
          if (existing != null) {
            skippedKnown++;
            // MediaStore’da GPS belirdi → kayıtlı medyayı güncelle.
            if (!existing.hasLocation &&
                f.knownLat != null &&
                f.knownLng != null) {
              final point = latLngOrNull(f.knownLat, f.knownLng);
              if (point != null) {
                await repo.updateLocation(
                  id: existing.id,
                  lat: point.latitude,
                  lng: point.longitude,
                  persist: false,
                  notify: false,
                );
                gpsFilled++;
              }
            }
            continue;
          }
          fresh.add(f);
        }
        if (gpsFilled > 0) {
          await repo.flush(notify: true);
        }
        if (fresh.isEmpty) {
          if (mounted) {
            if (_isPhoneBulkSource(source)) {
              if (!background || (showSummaryWhenEmpty && gpsFilled > 0)) {
                setState(() => _status = null);
                phoneSummary = gpsFilled > 0
                    ? '$gpsFilled GPS güncellendi\n$skippedKnown kayıtlı'
                    : 'Yeni medya yok\n$skippedKnown kayıtlı';
              } else {
                setState(() => _status = null);
              }
            } else {
              setState(() {
                _status = gpsFilled > 0
                    ? '"${source.label}": $gpsFilled GPS güncellendi · '
                        '$skippedKnown kayıtlı'
                    : '"${source.label}": yeni yok · $skippedKnown kayıtlı atlandı';
              });
            }
          }
        } else {
          if (mounted && (skippedKnown > 0 || gpsFilled > 0)) {
            setState(
              () => _status =
                  '"${source.label}": ${fresh.length} yeni'
                  '${skippedKnown > 0 ? ' · $skippedKnown atlandı' : ''}'
                  '${gpsFilled > 0 ? ' · $gpsFilled GPS' : ''}…',
            );
          }
          items = fresh;
          final beforeIds = {for (final m in repo.items) m.id};
          final stats = await _ingest(items, source: source, bulkMode: bulk);
          if (_isPhoneBulkSource(source) && !stats.cancelled) {
            final newly = [
              for (final m in repo.items)
                if (!beforeIds.contains(m.id)) m,
            ];
            phoneLocated = [
              for (final m in newly)
                if (m.hasLocation) m,
            ];
            phoneMissing = [
              for (final m in newly)
                if (!m.hasLocation) m,
            ];
            final fail =
                stats.failed > 0 ? ' · ${stats.failed} okunamadı' : '';
            phoneSummary =
                '${stats.added} yeni medya bulundu\n'
                '${stats.withGps} GPS’li · ${stats.missing} GPS’siz$fail';
          }
        }
      } else {
        await _ingest(items, source: source, bulkMode: bulk);
      }
    } catch (e) {
      if (!mounted) return;
      final msg = '$e';
      setState(() {
        _status = msg.contains('encodable') || msg.contains('NaN')
            ? 'Bazı dosyalarda bozuk GPS vardı; geçerli medya yine eklendi. Uygulama 0.6.2+ olmalı.'
            : 'Klasör okunamadı: $e';
      });
    } finally {
      if (mounted) {
        if (background) {
          setState(() {
            _autoScanRunning = false;
            _mapClusters = _safeClusters(context.read<MediaRepository>());
            if (_status == 'Arka planda telefon taranıyor…') {
              _status = null;
            }
          });
        } else {
          setState(_endBusy);
        }
      }
    }
    if (phoneSummary != null && mounted) {
      final trimmed = phoneSummary.trim();
      final noNewMedia = trimmed.startsWith('Yeni medya yok') ||
          trimmed.startsWith('0 yeni medya');
      if (!noNewMedia) {
        if (phoneLocated.isNotEmpty || phoneMissing.isNotEmpty) {
          await _showPhoneImportSummaryDialog(
            title: phoneTitle,
            message: phoneSummary,
            located: phoneLocated,
            missing: phoneMissing,
          );
        } else {
          await _showImportSummaryDialog(
            title: phoneTitle,
            message: phoneSummary,
          );
        }
      }
    }
  }

  /// Açılışta bir kez: kayıtlıları atla, yalnızca yeni medyayı ekle (hafif).
  Future<void> _startupPhoneRescan() async {
    if (_startupScanDone || _busy || _gpsBgRunning || _autoScanRunning) {
      return;
    }
    _startupScanDone = true;
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    if (!await hasPhoneMediaAccessSilently()) return;

    final repo = context.read<MediaRepository>();
    try {
      final knownIds = <String>{};
      final needGpsIds = <String>{};
      for (final m in repo.items) {
        final id = phoneAssetIdFromRelativePath(m.relativePath);
        if (id == null) continue;
        knownIds.add(id);
        if (!m.hasLocation) needGpsIds.add(id);
      }
      final picked = await scanEntirePhoneMedia(
        knownAssetIds: knownIds.isEmpty ? null : knownIds,
        needGpsAssetIds: needGpsIds.isEmpty ? null : needGpsIds,
      );
      if (!mounted || picked.items.isEmpty) return;
      await _ingestPick(
        picked,
        bulkMode: true,
        preferSourceId: phoneSourceId,
        background: true,
        showSummaryWhenEmpty: false,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _autoScanRunning = false;
        });
      }
    }
  }

  Future<void> _onDrop(DropDoneDetails details) async {
    if (_busy) return;
    final loose = <FolderMediaRef>[];
    final trackFiles = <PickedTrackFile>[];
    for (final x in details.files) {
      final path = x.path;
      if (path.isEmpty) continue;
      if (localIsDirectorySync(path)) {
        setState(() {
          _beginBusy();
          _status = 'Klasör listeleniyor…';
        });
        try {
          final result = await scanMediaDirectory(
            path,
            onProgress: (n, _) {
              if (mounted && !_cancel) {
                setState(() => _status = 'Klasör taranıyor… $n medya');
              }
            },
            isCancelled: () => _cancel,
          );
          if (!mounted) return;
          if (_cancel && result.items.isEmpty) {
            setState(() {
              _endBusy();
              _status = 'Tarama iptal edildi.';
            });
            return;
          }
          await _ingestPick(result, alreadyBusy: true);
        } catch (e) {
          if (mounted) {
            setState(() {
              _endBusy();
              _status = 'Klasör okunamadı: $e';
            });
          }
        }
      } else if (localIsFileSync(path)) {
        final name = p.basename(path);
        final maybeTrackBytes = await readLocalTextFileLimited(
          path,
          maxBytes: trackFileMaxBytes,
        );
        if (maybeTrackBytes != null &&
            maybeTrackBytes.isNotEmpty &&
            isAcceptableTrackFile(name: name, bytes: maybeTrackBytes)) {
          final kind = detectTrackFormat(
            fileName: name,
            bytes: maybeTrackBytes,
          )!;
          trackFiles.add(
            PickedTrackFile(
              name: ensureTrackExtension(name, kind),
              bytes: maybeTrackBytes,
            ),
          );
        } else if (isMediaName(name)) {
          final size = await localFileLength(path);
          loose.add(
            FolderMediaRef(
              name: name,
              size: size,
              relativePath: name,
              localPath: path,
              lastModified: await localFileModified(path),
              readHead: (maxBytes) => readLocalFileHead(path, maxBytes),
            ),
          );
        }
      }
    }
    if (trackFiles.isNotEmpty && mounted) {
      setState(() {
        _tracksOpen = false;
        _showMissing = false;
        _status = 'İzler ekleniyor: 0/${trackFiles.length}…';
      });
      final tracksRepo = context.read<TrackRepository>();
      var added = 0;
      var dup = 0;
      var failed = 0;
      for (var i = 0; i < trackFiles.length; i++) {
        if (!mounted) return;
        final f = trackFiles[i];
        setState(
          () => _status = 'İz okunuyor ${i + 1}/${trackFiles.length}: ${f.name}…',
        );
        final t = await compute(
          parseTrackIsolate,
          <String, Object>{'fileName': f.name, 'bytes': f.bytes},
        );
        if (t == null) {
          failed++;
          continue;
        }
        final isNew = await tracksRepo.addIfNew(t);
        if (!isNew) {
          dup++;
          setState(() => _status = 'Bu rota zaten var: ${t.name}');
          await Future<void>.delayed(const Duration(seconds: 1));
          continue;
        }
        added++;
        setState(() => _status = 'İz eklendi $added/${trackFiles.length}: ${t.name}');
        if (added == 1) _fitVisible(includeTracks: true);
        await Future<void>.delayed(Duration.zero);
      }
      if (!mounted) return;
      setState(() {
        _status = added == 0 && dup > 0
            ? 'Seçilen rotalar zaten yüklü'
            : '$added iz eklendi'
                '${failed > 0 ? ' · $failed okunamadı' : ''}'
                '${dup > 0 ? ' · $dup zaten vardı' : ''}';
      });
      if (added > 0) _fitVisible(includeTracks: true);
    }
    if (loose.isEmpty || !mounted) return;
    await _ingestPick(
      FolderPickResult(
        folderName: loose.length == 1
            ? loose.first.name
            : '${loose.length} dosya',
        items: loose,
      ),
    );
  }

  Future<
      ({
        int added,
        int withGps,
        int missing,
        int failed,
        bool cancelled,
      })> _ingest(
    List<FolderMediaRef> files, {
    required MediaSource source,
    bool bulkMode = false,
  }) async {
    final repo = context.read<MediaRepository>();
    var withGps = 0;
    var added = 0;
    var missing = 0;
    var failed = 0;
    final kindCounts = {for (final k in MediaKind.values) k: 0};
    final photoLimit = bulkMode ? bulkPhotoHeadBytes : photoHeadBytes;
    final videoLimitGeneric = bulkMode ? bulkVideoHeadBytes : videoHeadBytes;
    final videoLimitGps = kIsWeb
        ? webGpsVideoHeadBytes
        : (bulkMode ? bulkGpsVideoHeadBytes : videoHeadBytes);
    final progressEvery = kIsWeb ? 1 : (bulkMode ? 40 : 8);
    final persistEvery = bulkMode ? 64 : 8;

    // Tür filtresi yalnızca harita/liste görünümünü etkiler — tarama her
    // zaman foto + video + GoPro + drone ekler.
    for (var i = 0; i < files.length; i++) {
      if (_cancel) break;
      final file = files[i];
      if (mounted && i % progressEvery == 0) {
        setState(
          () => _status = _cancel
              ? 'İptal ediliyor…'
              : '${source.label}: ${i + 1}/${files.length} · $withGps GPS · $missing yok · ${kindCountsLabel(kindCounts)}',
        );
      }
      // Her dosyada nefes — İptal tuşu bir sonraki dosyada işlensin.
      await Future<void>.delayed(Duration.zero);
      if (_cancel) break;
      if (!isMediaName(file.name) &&
          !(file.mimeType?.startsWith('image/') ?? false) &&
          !(file.mimeType?.startsWith('video/') ?? false)) {
        failed++;
        continue;
      }
      final kind =
          detectKind(file.name, phoneLibrary: _isPhoneBulkSource(source)) ??
          (file.isVideo ? MediaKind.video : MediaKind.photo);
      final needsDeepGps = kind == MediaKind.gopro ||
          kind == MediaKind.drone ||
          looksLikeGoproChapterName(file.name);
      final videoLimit = needsDeepGps ? videoLimitGps : videoLimitGeneric;
      final rel = file.relativePath ?? file.name;
      final ephemeralWeb =
          kIsWeb ||
          file.localPath == null ||
          file.localPath!.isEmpty ||
          isWebPlayableUrl(file.localPath);
      try {
        final existing = repo.findByIndex(
          sourceId: source.id,
          relativePath: rel,
          size: file.size,
        );
        if (existing != null) {
          var located = existing.hasLocation;
          if (existing.kind != kind &&
              _isPhoneBulkSource(source) &&
              kind == MediaKind.video &&
              existing.kind == MediaKind.gopro &&
              !looksLikeGoproChapterName(file.name)) {
            await repo.updateKind(
              id: existing.id,
              kind: MediaKind.video,
              persist: false,
              notify: false,
            );
          }
          if (existing.kind != kind &&
              _isPhoneBulkSource(source) &&
              kind == MediaKind.drone &&
              existing.kind != MediaKind.drone) {
            await repo.updateKind(
              id: existing.id,
              kind: MediaKind.drone,
              persist: false,
              notify: false,
            );
          }
          // Web: aynı oturumda yeni blob URL’yi kaydet (önizleme için).
          if (ephemeralWeb &&
              isWebPlayableUrl(file.localPath) &&
              existing.localPath != file.localPath) {
            await repo.updateLocalPath(
              id: existing.id,
              localPath: file.localPath,
              persist: false,
            );
          }
          // Web: eski kayıtta bayt/blob yoksa aynı dosyadan doldur (ağır; toplu değil).
          if (ephemeralWeb && !bulkMode) {
            final hasPreview =
                repo.cachedBytes(existing.id) != null ||
                await repo.bytesOf(existing.id) != null;
            if (existing.isVideo) {
              if (!hasPreview) {
                Uint8List? head;
                try {
                  head = await file.readHead(videoLimit);
                } catch (_) {}
                final preview = await extractVideoPreviewBytes(
                  localPath: file.localPath,
                  relativePath: file.relativePath,
                  head: head,
                );
                if (preview != null) {
                  await repo.putPreviewBytes(existing.id, preview);
                }
              }
              if (isWebPlayableUrl(file.localPath) &&
                  existing.localPath != file.localPath) {
                await repo.updateLocalPath(
                  id: existing.id,
                  localPath: file.localPath,
                  persist: false,
                );
              }
              if (!located) {
                Uint8List? head;
                try {
                  head = await file.readHead(videoLimit);
                } catch (_) {}
                final gps = await _extractVideoGpsFor(
                  name: file.name,
                  localPath: file.localPath,
                  head: head,
                  relativePath: file.relativePath,
                  deepScan: needsDeepGps,
                  needsDeepGps: needsDeepGps,
                );
                if (gps != null) {
                  await repo.updateLocation(
                    id: existing.id,
                    lat: gps.latitude,
                    lng: gps.longitude,
                    persist: false,
                    notify: false,
                  );
                  located = true;
                }
              }
            } else if (file.size > 0) {
              try {
                final bytes = (!hasPreview || !located)
                    ? await file.readHead(
                        math.min(file.size, webStorePhotoBytes),
                      )
                    : null;
                if (bytes != null && bytes.isNotEmpty) {
                  if (!hasPreview) {
                    await repo.putPreviewBytes(existing.id, bytes);
                  }
                  if (!located) {
                    final gps = await extractExifGps(bytes);
                    final taken = await extractExifTakenAt(bytes);
                    if (gps != null) {
                      await repo.updateLocation(
                        id: existing.id,
                        lat: gps.latitude,
                        lng: gps.longitude,
                        takenAt: taken,
                        persist: false,
                        notify: false,
                      );
                      located = true;
                    }
                  }
                }
              } catch (_) {}
            }
          } else if (!bulkMode && existing.isVideo) {
            final hasPreview =
                repo.cachedBytes(existing.id) != null ||
                await repo.bytesOf(existing.id) != null;
            if (!hasPreview) {
              Uint8List? head;
              try {
                head = await file.readHead(videoLimit);
              } catch (_) {}
              final preview = await extractVideoPreviewBytes(
                localPath: file.localPath,
                relativePath: file.relativePath,
                head: head,
              );
              if (preview != null) {
                await repo.putPreviewBytes(existing.id, preview);
              }
            }
          }
          added++;
          kindCounts[existing.kind] = (kindCounts[existing.kind] ?? 0) + 1;
          if (located) {
            withGps++;
          } else {
            missing++;
          }
          continue;
        }
        final isPhoto = kind == MediaKind.photo;
        // Web / blob: disk yolu yok — blob URL + küçük head (tam dosya yazma).
        final ephemeral =
            kIsWeb ||
            file.localPath == null ||
            file.localPath!.isEmpty ||
            isWebPlayableUrl(file.localPath);
        final headLimit = isPhoto
            ? (ephemeral && file.size > 0
                  ? math.min(file.size, webStorePhotoBytes)
                  : (file.size <= 0
                        ? photoLimit
                        : (file.size <= previewStoreBytes
                              ? file.size
                              : photoLimit)))
            : videoLimit;

        LatLng? gps;
        DateTime? taken = file.lastModified;
        if (file.knownLat != null && file.knownLng != null) {
          gps = latLngOrNull(file.knownLat, file.knownLng);
        }

        Uint8List? head;
        final needHead =
            gps == null ||
            (isPhoto && ephemeral && file.size > 0) ||
            (!bulkMode &&
                isPhoto &&
                file.size > 0 &&
                file.size <= previewStoreBytes);
        if (needHead) {
          try {
            final limit =
                gps != null &&
                    isPhoto &&
                    file.size > 0 &&
                    !bulkMode &&
                    !ephemeral
                ? file.size
                : headLimit;
            head = await file.readHead(limit);
          } catch (_) {
            head = null;
          }
        }

        if (gps == null && head != null && head.isNotEmpty) {
          try {
            if (isPhoto) {
              gps = await extractExifGps(head);
              taken = await extractExifTakenAt(head) ?? taken;
            } else {
              gps = await _extractVideoGpsFor(
                name: file.name,
                localPath: file.localPath,
                head: head,
                relativePath: file.relativePath,
                deepScan: !bulkMode || needsDeepGps,
                needsDeepGps: needsDeepGps,
                bulkMode: bulkMode,
              );
            }
          } catch (_) {
            // GPS okunamasa da dosya kütüphaneye girer.
          }
        } else if (gps == null && !isPhoto) {
          try {
            gps = await _extractVideoGpsFor(
              name: file.name,
              localPath: file.localPath,
              head: head,
              relativePath: file.relativePath,
              deepScan: !bulkMode || needsDeepGps,
              needsDeepGps: needsDeepGps,
              bulkMode: bulkMode,
            );
          } catch (_) {}
        }
        // NaN/Infinity asla Hive/jsonEncode veya MarkerLayer'a girmesin.
        if (gps != null && !(gps.latitude.isFinite && gps.longitude.isFinite)) {
          gps = null;
        }

        if (gps != null) {
          withGps++;
        } else {
          missing++;
        }

        // Önizleme: web’de HEIC’i Hive’a yazma (Image.memory çözemez) —
        // blob URL ile göster. JPEG ise küçük head sakla.
        Uint8List? preview;
        if (!bulkMode || kIsWeb) {
          if (isPhoto) {
            if (head != null &&
                head.isNotEmpty &&
                looksLikeJpeg(head) &&
                !looksLikeHeic(head) &&
                (ephemeral || file.size <= previewStoreBytes)) {
              preview = head;
            }
          } else if (!bulkMode || kIsWeb) {
            preview = await extractVideoPreviewBytes(
              localPath: file.localPath,
              relativePath: file.relativePath,
              head: head,
            );
          }
        }

        var localPath = file.localPath;
        // Web video: blob URL yeterli — tam dosyayı RAM/Hive’a kopyalama.
        if (!isPhoto && ephemeral && kIsWeb) {
          if (!isWebPlayableUrl(localPath)) {
            localPath = null;
          }
        }

        await repo.add(
          name: file.name,
          kind: kind,
          sourceId: source.id,
          bytes: preview,
          relativePath: rel,
          localPath: localPath,
          sizeBytes: file.size,
          lat: gps?.latitude,
          lng: gps?.longitude,
          takenAt: taken,
          persist:
              i == files.length - 1 || i % persistEvery == persistEvery - 1,
          notify: false,
        );
        added++;
        kindCounts[kind] = (kindCounts[kind] ?? 0) + 1;
      } catch (_) {
        failed++;
      }
    }
    await repo.flush(notify: true);
    if (!mounted) {
      return (
        added: added,
        withGps: withGps,
        missing: missing,
        failed: failed,
        cancelled: _cancel,
      );
    }
    final kindsText = kindCountsLabel(kindCounts);
    final failText = failed > 0 ? ' · $failed okunamadı' : '';
    final tip = bulkMode && missing > 0
        ? ' · GPS eksikler için “yeniden dene”'
        : (kIsWeb && missing > 0
              ? ' · iPhone foto GPS’i gizleyebilir; GoPro için yeniden dene'
              : '');
    final phoneBulk = _isPhoneBulkSource(source);
    setState(() {
      _showMissing = false;
      _panelCluster = null;
      // Yeni eklenen türler haritada görünsün diye filtreyi aç.
      _kinds.addAll(MediaKind.values);
      if (phoneBulk && !_cancel) {
        // Alt çubuk yerine ortada kısa özet diyalogu (_ingestPick’te).
        _status = null;
      } else {
        _status = _cancel
            ? 'Tarama durdu: $added medya ($kindsText) · $withGps GPS · $missing konum yok$failText$tip'
            : '"${source.label}": $added medya ($kindsText) · $withGps GPS · $missing konum yok$failText$tip';
      }
    });
    _fitVisible();
    return (
      added: added,
      withGps: withGps,
      missing: missing,
      failed: failed,
      cancelled: _cancel,
    );
  }

  bool _isPhoneBulkSource(MediaSource source) =>
      source.id == phoneSourceId ||
      isPhoneAllSourceLabel(source.label) ||
      isPhoneAlbumSourceId(source.id);

  Future<LatLng?> Function()? _phoneDjiSidecarFor(String name) {
    if (kIsWeb) return null;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return null;
    }
    if (!looksLikeDjiVideoName(name)) return null;
    return () => readPhoneDjiSidecarGps(name);
  }

  Future<LatLng?> _extractVideoGpsFor({
    required String name,
    required String? localPath,
    Uint8List? head,
    Uint8List? tail,
    String? relativePath,
    required bool deepScan,
    required bool needsDeepGps,
    bool bulkMode = false,
  }) =>
      extractVideoGps(
        localPath: localPath,
        head: head,
        tail: tail,
        relativePath: relativePath,
        deepScan: deepScan,
        maxScanBytes:
            needsDeepGps ? videoGpsScanBytes : (bulkMode ? videoHeadBytes : videoGpsScanBytes),
        maxTailBytes: needsDeepGps ? videoGpsTailBytes : 0,
        phoneDjiSidecar: _phoneDjiSidecarFor(name),
        isCancelled: () => _cancel,
      );

  /// Genel özet — ortada, Tamam ile kapanır (GPS retry vb.).
  Future<void> _showImportSummaryDialog({
    required String title,
    required String message,
  }) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF0A1C28),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          title: Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          content: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.4,
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Tamam'),
            ),
          ],
        );
      },
    );
  }

  /// Son telefon taramasında eklenen medya özeti.
  /// Viewer üstte açılır; yalnızca Kapat raporu kapatır.
  Future<void> _showPhoneImportSummaryDialog({
    required String title,
    required String message,
    required List<LibraryMedia> located,
    required List<LibraryMedia> missing,
  }) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            backgroundColor: const Color(0xFF0A1C28),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            title: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton(
                      onPressed: located.isEmpty
                          ? null
                          : () {
                              openMediaViewer(
                                ctx,
                                items: located,
                              );
                            },
                      child: Text('Konumluları Göster (${located.length})'),
                    ),
                    FilledButton.tonal(
                      onPressed: missing.isEmpty
                          ? null
                          : () {
                              openMediaViewer(
                                ctx,
                                items: missing,
                              );
                            },
                      child: Text('Konumsuzları Göster (${missing.length})'),
                    ),
                    OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Kapat'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _retryMissingGps({bool forceAll = false}) async {
    if (_busy || _gpsBgRunning) return;
    final repo = context.read<MediaRepository>();
    final allMissing = _missingOf(repo);
    if (allMissing.isEmpty) return;

    if (forceAll) {
      await repo.clearGpsDeepTriedForMissing(persist: true);
    }
    // Seçili türler (_kinds) zaten _missingOf’ta; GoPro/DJI önce.
    final targets = (forceAll
            ? allMissing
            : allMissing.where((m) => !m.gpsDeepTried).toList())
        ..sort((a, b) => _gpsRetryKindOrder(a.kind) - _gpsRetryKindOrder(b.kind));
    final skipped = allMissing.length - targets.length;
    if (targets.isEmpty) {
      if (!mounted) return;
      setState(() {
        _status =
            'Hepsi daha önce denendi ($skipped). Uzun basınca zorla yeniden dener.';
      });
      return;
    }

    final kindHint = kindCountsLabel({
      for (final k in MediaKind.values)
        k: targets.where((m) => m.kind == k).length,
    });
    setState(() {
      _gpsBgRunning = true;
      _cancel = false;
      // Pin kümesini dondur — her GPS bildiriminde yeniden kümeleme ANR.
      _mapClusters = _safeClusters(repo);
      _status = skipped > 0
          ? 'Arka planda GPS ($kindHint): ${targets.length} · $skipped atlandı…'
          : 'Arka planda GPS ($kindHint)…';
    });
    var found = 0;
    var checked = 0;
    var reclassified = 0;
    try {
      for (var i = 0; i < targets.length; i++) {
        if (_cancel) break;
        var item = targets[i];
        // UI’ye nefes — harita / menü boyansın.
        await Future<void>.delayed(Duration.zero);
        if (mounted) {
          setState(
            () => _status =
                'GPS ${_kindTitle(item.kind)}: ${i + 1}/${targets.length} · $found bulundu'
                '${skipped > 0 ? ' · $skipped atlandı' : ''}'
                ' · arka plan',
          );
        }
        var gotGps = false;
        var couldRead = false;
        try {
          // Telefon + belirsiz ad → video; GX012490 bölüm adı GoPro kalır.
          final phoneLib = isPhoneLibrarySourceId(item.sourceId);
          if (phoneLib &&
              item.kind == MediaKind.gopro &&
              !looksLikeGoproChapterName(item.name)) {
            final byName = detectKind(item.name, phoneLibrary: true);
            if (byName == MediaKind.video) {
              await repo.updateKind(
                id: item.id,
                kind: MediaKind.video,
                persist: false,
                notify: false,
              );
              item = item.copyWith(kind: MediaKind.video);
              reclassified++;
            }
          }
          if (item.kind == MediaKind.video &&
              looksLikeGoproChapterName(item.name)) {
            await repo.updateKind(
              id: item.id,
              kind: MediaKind.gopro,
              persist: false,
              notify: false,
            );
            item = item.copyWith(kind: MediaKind.gopro);
            reclassified++;
          }
          if (item.kind == MediaKind.video && looksLikeDjiVideoName(item.name)) {
            await repo.updateKind(
              id: item.id,
              kind: MediaKind.drone,
              persist: false,
              notify: false,
            );
            item = item.copyWith(kind: MediaKind.drone);
            reclassified++;
          }

          LatLng? gps;
          DateTime? taken;
          final isPhoto = item.kind == MediaKind.photo;
          // Telefon videosu: hafif baş+kuyruk. Gerçek GoPro/DJI: derin.
          final needsDeepVideo = !isPhoto &&
              (item.kind == MediaKind.gopro ||
                  item.kind == MediaKind.drone ||
                  looksLikeGoproChapterName(item.name) ||
                  looksLikeDjiVideoName(item.name));
          final lightVideo = !isPhoto && !needsDeepVideo;
          final headLimit = isPhoto
              ? photoHeadBytes
              : (lightVideo ? videoGpsLightHeadBytes : videoGpsScanBytes);
          final tailLimit = isPhoto
              ? 0
              : (lightVideo ? videoGpsLightTailBytes : videoGpsTailBytes);
          final phoneId = phoneAssetIdFromRelativePath(item.relativePath);
          Uint8List? head;
          Uint8List? tail;
          String? path = item.localPath;

          if (phoneId != null && hostIsAndroid) {
            final got = await readPhoneAssetGpsDeep(
              assetId: phoneId,
              isPhoto: isPhoto,
              headLimit: headLimit,
              tailLimit: tailLimit,
            );
            checked++;
            head = got.head;
            tail = got.tail;
            path = got.path ?? path;
            couldRead = (head != null && head.isNotEmpty) ||
                (tail != null && tail.isNotEmpty) ||
                (path != null && path.isNotEmpty) ||
                (got.lat != null && got.lng != null);
            if (got.lat != null && got.lng != null) {
              gps = latLngOrNull(got.lat, got.lng);
            }
            if (gps == null && isPhoto) {
              if (head != null && head.isNotEmpty) {
                gps = await extractExifGps(head);
                taken = await extractExifTakenAt(head);
              }
            } else if (gps == null) {
              gps = await extractVideoGps(
                localPath: path,
                head: head,
                tail: tail,
                relativePath: item.relativePath,
                deepScan: !lightVideo,
                maxScanBytes: headLimit,
                maxTailBytes: tailLimit,
                phoneDjiSidecar: _phoneDjiSidecarFor(item.name),
                isCancelled: () => _cancel,
              );
            }
          } else {
            if (path != null &&
                path.isNotEmpty &&
                await localFileExists(path)) {
              couldRead = true;
              final size = await localFileLength(path);
              final limit = isPhoto
                  ? (size <= 0
                        ? photoHeadBytes
                        : (size <= previewStoreBytes ? size : photoHeadBytes))
                  : headLimit;
              if (size > 0 && limit > 0) {
                head = await readLocalFileHead(
                  path,
                  limit,
                  isCancelled: () => _cancel,
                );
                if (_cancel) break;
              }
              if (!isPhoto && tailLimit > 0 && size > limit) {
                tail = await readLocalFileTail(
                  path,
                  math.min(tailLimit, size),
                  isCancelled: () => _cancel,
                );
                if (_cancel) break;
              }
            }
            if ((head == null || head.isEmpty) && item.sizeBytes != null) {
              final limit = isPhoto
                  ? (item.sizeBytes! <= previewStoreBytes
                        ? item.sizeBytes!
                        : photoHeadBytes)
                  : videoHeadBytes;
              head = await webSessionReadHead(
                item.name,
                item.sizeBytes!,
                limit,
              );
              if (head != null && head.isNotEmpty) couldRead = true;
            }
            head ??= await repo.bytesOf(item.id);
            if (head != null && head.isNotEmpty) couldRead = true;
            if (head == null || head.isEmpty) {
              if (isPhoto) {
                if (couldRead) {
                  await repo.markGpsDeepTried(id: item.id);
                }
                continue;
              }
              checked++;
              gps = await extractVideoGps(
                localPath: item.localPath,
                relativePath: item.relativePath,
                deepScan: !lightVideo,
                maxScanBytes: headLimit,
                maxTailBytes: tailLimit,
                phoneDjiSidecar: _phoneDjiSidecarFor(item.name),
                isCancelled: () => _cancel,
              );
            } else {
              checked++;
              if (isPhoto) {
                gps = await extractExifGps(head);
                taken = await extractExifTakenAt(head);
              } else {
                gps = await extractVideoGps(
                  localPath: item.localPath,
                  head: head,
                  tail: tail,
                  relativePath: item.relativePath,
                  deepScan: !lightVideo,
                  maxScanBytes: headLimit,
                  maxTailBytes: tailLimit,
                  phoneDjiSidecar: _phoneDjiSidecarFor(item.name),
                  isCancelled: () => _cancel,
                );
              }
            }
          }

          // GPMF imzası: telefon videosunu GoPro’ya yükselt + derin tara.
          if (!isPhoto && gps == null && !_cancel) {
            final hasGpmf = (head != null && containsGpmfSignature(head)) ||
                (tail != null && containsGpmfSignature(tail));
            if (hasGpmf) {
              if (item.kind == MediaKind.video) {
                await repo.updateKind(
                  id: item.id,
                  kind: MediaKind.gopro,
                  persist: false,
                  notify: false,
                );
                item = item.copyWith(kind: MediaKind.gopro);
              }
              if (lightVideo || item.kind == MediaKind.gopro) {
                gps = await extractVideoGps(
                  localPath: path ?? item.localPath,
                  relativePath: item.relativePath,
                  deepScan: true,
                  maxScanBytes: videoGpsScanBytes,
                  maxTailBytes: videoGpsTailBytes,
                  phoneDjiSidecar: _phoneDjiSidecarFor(item.name),
                  isCancelled: () => _cancel,
                );
              }
            }
          }

          if (gps != null) {
            await repo.updateLocation(
              id: item.id,
              lat: gps.latitude,
              lng: gps.longitude,
              takenAt: taken,
              persist: false,
              notify: false,
            );
            found++;
            gotGps = true;
            // Ara sıra pinleri yenile (her dosyada değil — ANR).
            if (found % 8 == 0 && mounted) {
              await repo.flush(notify: false);
              setState(() {
                _mapClusters = _safeClusters(repo);
              });
            }
          }
        } catch (_) {}
        if (_cancel) break;
        // Okunamadıysa «denenmiş» işaretleme — sonra tekrar denenebilsin.
        if (!gotGps && couldRead) {
          await repo.markGpsDeepTried(id: item.id);
        }
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await repo.flush(notify: true);
    } finally {
      final cancelled = _cancel;
      if (mounted) {
        setState(() {
          _gpsBgRunning = false;
          _status = null;
          _mapClusters = _safeClusters(context.read<MediaRepository>());
        });
        if (found > 0) _fitVisible();
        await _showGpsRetryReportDialog(
          checked: checked,
          found: found,
          skipped: skipped,
          reclassified: reclassified,
          cancelled: cancelled,
          total: targets.length,
        );
      }
    }
  }

  Future<void> _showGpsRetryReportDialog({
    required int checked,
    required int found,
    required int skipped,
    required int reclassified,
    required bool cancelled,
    required int total,
  }) async {
    if (!mounted) return;
    final lines = <String>[
      cancelled ? 'Tarama iptal edildi.' : 'Tarama tamamlandı.',
      '$checked / $total medya okundu.',
      found > 0 ? '$found konum bulundu.' : 'Yeni konum bulunamadı.',
      if (skipped > 0) '$skipped daha önce denenmiş (atlandı).',
      if (reclassified > 0)
        '$reclassified dosya GoPro değil → telefon videosu olarak düzeltildi.',
    ];
    await _showImportSummaryDialog(
      title: 'GPS tarama raporu',
      message: lines.join('\n'),
    );
  }

  int _gpsRetryKindOrder(MediaKind kind) => switch (kind) {
        MediaKind.gopro => 0,
        MediaKind.drone => 1,
        MediaKind.video => 2,
        MediaKind.photo => 3,
      };

  void _closeMenus() {
    _sourcesOpen = false;
    _tracksOpen = false;
    _kindMenu = null;
  }

  void _goToPlace(PlaceHit place) {
    setState(() {
      _places = [];
      _showMissing = false;
    });
    if (place.bbox != null && place.bbox!.length == 4) {
      final b = place.bbox!;
      _fitMapToBounds(
        LatLngBounds(LatLng(b[0], b[2]), LatLng(b[1], b[3])),
        padding: const EdgeInsets.all(48),
        maxZoom: 14,
      );
    } else {
      _map.move(LatLng(place.latitude, place.longitude), 12);
    }
  }

  void _fitVisible({bool includeTracks = false}) {
    final repo = context.read<MediaRepository>();
    final clusters = _clustersOf(repo);
    final points = <LatLng>[
      for (final c in clusters)
        if (c.latLng.latitude.isFinite && c.latLng.longitude.isFinite) c.latLng,
    ];
    // Fit-all: medya + izler birlikte (yalnızca medya boşsa da izler).
    if (includeTracks || points.isEmpty) {
      final tracks = context.read<TrackRepository>().visibleTracks;
      for (final t in tracks) {
        final b = t.bounds;
        if (b != null &&
            b.south.isFinite &&
            b.north.isFinite &&
            b.west.isFinite &&
            b.east.isFinite) {
          points
            ..add(LatLng(b.south, b.west))
            ..add(LatLng(b.north, b.east));
        } else {
          for (final p in t.points) {
            if (isValidGps(p.latitude, p.longitude)) {
              points.add(p.latLng);
            }
          }
        }
      }
    }
    if (points.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        if (points.length == 1) {
          _map.moveAndRotate(points.first, 13, 0);
          return;
        }
        final bounds = LatLngBounds.fromPoints(points);
        final latSpan = (bounds.north - bounds.south).abs();
        final lngSpan = (bounds.east - bounds.west).abs();
        // Geniş yayılımda büyük UI dolgusu zoom'u gereksiz uzaklaştırır;
        // dar yayılımda üst çubuk/panel için daha fazla boşluk bırak.
        final wide = latSpan > 40 || lngSpan > 80;
        final padding = wide
            ? const EdgeInsets.fromLTRB(16, 56, 16, 28)
            : const EdgeInsets.fromLTRB(36, 120, 36, 72);
        _fitMapToBounds(bounds, padding: padding, maxZoom: 15);
      } catch (_) {
        /* harita henüz bağlı değil */
      }
    });
  }

  /// Dünya kutusu — merkez bu sınırlarda kalır (containCenter).
  /// Kenar kilidi (contain) YOK: dikey telefonda boylamı sığdırmak için
  /// kutuplar kesilebilir; böylece tüm dünya yatayda görünür.
  static final _worldBounds = LatLngBounds(
    const LatLng(-85.0511, -180),
    const LatLng(85.0511, 180),
  );

  static final _worldCenterConstraint =
      CameraConstraint.containCenter(bounds: _worldBounds);

  /// Ekran genişliğine tam 360° boylam sığdıran en küçük zoom.
  /// (Web Mercator: zoom 0’da dünya = 256 px.) Üst/alt kutuplar kesilebilir.
  double _minZoomForFullWorldWidth([Size? size]) {
    final w = size?.width ?? (() {
      try {
        return _map.camera.size.width;
      } catch (_) {
        return 0.0;
      }
    })();
    if (!w.isFinite || w < 32) return 1.0;
    final z = math.log(w / 256.0) / math.ln2;
    if (!z.isFinite) return 1.0;
    return z.clamp(0.0, 5.0);
  }

  /// Sığdır: mümkünse tüm noktalar; gerekirse tam-boylam tabanına in
  /// (kutuplar kesilebilir — yan yana ikinci dünya yok).
  bool _fitMapToBounds(
    LatLngBounds bounds, {
    required EdgeInsets padding,
    double maxZoom = 15,
  }) {
    try {
      _map.rotate(0);
    } catch (_) {}
    final camera = _map.camera;
    final fitted = CameraFit.bounds(
      bounds: bounds,
      padding: padding,
      maxZoom: maxZoom,
    ).fit(camera);
    if (!fitted.zoom.isFinite || !fitted.center.latitude.isFinite) {
      return false;
    }

    final minZ = _minZoomForFullWorldWidth(camera.size);
    final hittingFloor = fitted.zoom < minZ;
    final targetZoom = hittingFloor ? minZ : fitted.zoom;
    final targetCenter =
        hittingFloor ? const LatLng(0, 0) : fitted.center;

    _map.move(targetCenter, targetZoom);
    if ((_map.camera.zoom - targetZoom).abs() < 0.08) return true;
    if (_isNear(_map.camera, fitted)) return true;

    final mid = hittingFloor ? const LatLng(0, 0) : _map.camera.center;
    _map.move(mid, targetZoom);
    return (_map.camera.zoom - targetZoom).abs() < 0.08 ||
        _map.move(fitted.center, camera.zoom);
  }

  /// [actual] kamera, hedeflenen [target] sığdırmaya (zoom + merkez) yeterince
  /// yakın mı — move()'un dönüş değeri yerine gerçek sonucu doğrulamak için.
  bool _isNear(MapCamera actual, MapCamera target) {
    return (actual.zoom - target.zoom).abs() < 0.08 &&
        (actual.center.latitude - target.center.latitude).abs() < 0.75 &&
        (actual.center.longitude - target.center.longitude).abs() < 0.75;
  }

  /// Cihaz konumu; yakındaki son günlerin medyası varsa onlarla sığdır.
  Future<void> _goToMyLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _status = 'Konum alınıyor…';
      _sourcesOpen = false;
      _tracksOpen = false;
      _kindMenu = null;
      _showMissing = false;
    });
    try {
      final me = await fetchDeviceLocation();
      if (!mounted) return;
      if (me == null) {
        setState(() {
          _locating = false;
          _status =
              'Konum alınamadı. Konum servisi ve uygulama konum iznini kontrol edin.';
        });
        return;
      }

      const nearbyM = 25000.0;
      final cutoff =
          DateTime.now().toUtc().subtract(const Duration(days: 5));
      final repo = context.read<MediaRepository>();
      final fitPoints = <LatLng>[me];
      for (final m in repo.visibleItems) {
        if (!m.hasLocation || !_kinds.contains(m.kind)) continue;
        final when = (m.takenAt ?? m.addedAt).toUtc();
        if (when.isBefore(cutoff)) continue;
        final ll = m.latLng;
        if (ll == null) continue;
        if (haversineMeters(
              me.latitude,
              me.longitude,
              ll.latitude,
              ll.longitude,
            ) <=
            nearbyM) {
          fitPoints.add(ll);
        }
      }

      setState(() {
        _locating = false;
        _status = null;
      });

      // Harita çizilsin (eksik kare / fitCamera sessiz hatası).
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (!mounted) return;
      try {
        if (fitPoints.length <= 1) {
          _map.moveAndRotate(me, 15, 0);
          return;
        }
        final bounds = _expandBoundsMinSpan(
          LatLngBounds.fromPoints(fitPoints),
          minLatSpan: 0.012,
          minLngSpan: 0.012,
        );
        _fitMapToBounds(
          bounds,
          padding: const EdgeInsets.fromLTRB(36, 120, 36, 72),
          maxZoom: 15,
        );
      } catch (_) {
        _map.move(me, 15);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _status = 'Konum: $e';
      });
    }
  }

  /// Çok dar sığdırmayı engelle — en az ~9 km’lik pencere.
  LatLngBounds _expandBoundsMinSpan(
    LatLngBounds b, {
    required double minLatSpan,
    required double minLngSpan,
  }) {
    final latSpan = (b.north - b.south).abs();
    final lngSpan = (b.east - b.west).abs();
    final padLat = latSpan < minLatSpan ? (minLatSpan - latSpan) / 2 : 0.0;
    final padLng = lngSpan < minLngSpan ? (minLngSpan - lngSpan) / 2 : 0.0;
    if (padLat == 0 && padLng == 0) return b;
    return LatLngBounds(
      LatLng(b.south - padLat, b.west - padLng),
      LatLng(b.north + padLat, b.east + padLng),
    );
  }

  List<LibraryMedia> _filtered(MediaRepository repo) {
    final tracks = context.read<TrackRepository>();
    final epoch = repo.mapEpoch;
    final filter = _mapFilterSignature(tracks);
    final cached = _filteredCache;
    if (cached != null &&
        epoch == _filteredCacheEpoch &&
        filter == _filteredCacheFilter) {
      return cached;
    }

    var items = repo.visibleItems.where((m) {
      if (!_kinds.contains(m.kind)) return false;
      final source = repo.sourceOf(m.sourceId);
      return itemMatchesQuery(
        name: m.name,
        relativePath: m.relativePath,
        sourceLabel: source?.label,
        query: _query,
      );
    });

    switch (_trackMediaFilter) {
      case _TrackMediaFilter.hidden:
        items = items.where((m) => !m.hasLocation);
        break;
      case _TrackMediaFilter.onTracks:
        final visible = tracks.visibleTracksList;
        if (visible.isEmpty) {
          items = items.where((m) => !m.hasLocation);
        } else {
          items = items.where(
            (m) => mediaMatchesTracks(m, visible),
          );
        }
        break;
      case _TrackMediaFilter.all:
        break;
    }
    final list = items.toList();
    _filteredCache = list;
    _filteredCacheEpoch = epoch;
    _filteredCacheFilter = filter;
    return list;
  }

  /// Harita pinleri — «iz üzerindeki» modunda GPS’siz medyayı zamana göre yerleştirir.
  List<LibraryMedia> _locatedForMap(MediaRepository repo) {
    final filtered = _filtered(repo);
    if (_trackMediaFilter == _TrackMediaFilter.hidden) {
      return const [];
    }
    if (_trackMediaFilter != _TrackMediaFilter.onTracks) {
      return filtered.where((m) => m.hasLocation).toList();
    }
    final tracks = context.read<TrackRepository>().visibleTracksList;
    if (tracks.isEmpty) return const [];
    final out = <LibraryMedia>[];
    for (final m in filtered) {
      final pos = resolveMediaOnTracks(m, tracks);
      if (pos == null) continue;
      if (m.hasLocation &&
          m.lat == pos.latitude &&
          m.lng == pos.longitude) {
        out.add(m);
      } else {
        out.add(
          m.copyWith(
            lat: pos.latitude,
            lng: pos.longitude,
            locationMissing: false,
          ),
        );
      }
    }
    return out;
  }

  List<LocationCluster> _clustersOf(MediaRepository repo) {
    return groupByLocation(_locatedForMap(repo));
  }

  List<LibraryMedia> _missingOf(MediaRepository repo) {
    if (_trackMediaFilter == _TrackMediaFilter.onTracks) {
      // Haritada zamana yerleştirilenleri «GPS yok» listesinden çıkar.
      final onMapIds = _locatedForMap(repo).map((m) => m.id).toSet();
      return _filtered(repo)
          .where((m) => !m.hasLocation && !onMapIds.contains(m.id))
          .toList();
    }
    return _filtered(repo).where((m) => !m.hasLocation).toList();
  }

  Future<void> _openCluster(LocationCluster cluster) async {
    // Tıklama anında ekranda görünen tüm medya — paneli / önizleyiciyi
    // yalnızca bu kümenin 2–3 öğesiyle sınırlamayalım. Kamerayı küçültüp
    // sığdırmıyoruz; aksi halde «görünen harita» listesi anlamsızlaşır.
    final viewport = _mediaInMapViewport(context.read<MediaRepository>());
    final items = <LibraryMedia>[];
    final seen = <String>{};
    for (final m in viewport) {
      if (seen.add(m.id)) items.add(m);
    }
    for (final m in cluster.items) {
      if (seen.add(m.id)) items.add(m);
    }
    items.sort((a, b) {
      final ta = a.takenAt ?? a.addedAt;
      final tb = b.takenAt ?? b.addedAt;
      return tb.compareTo(ta);
    });
    _clusterTapViewportSnapshot = items;
    _clusterTapCameraSnapshot = _map.camera;
    setState(() {
      _panelCluster = cluster;
      _showMissing = false;
      _sourcesOpen = false;
      _tracksOpen = false;
      _kindMenu = null;
      _trackNameLabel = null;
    });
    if (_isDesktop || MediaQuery.sizeOf(context).width >= 960) {
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF0A1C28),
      builder: (ctx) {
        final live = ctx.watch<MediaRepository>();
        final h = MediaQuery.sizeOf(ctx).height * 0.62;
        return SizedBox(
          height: h.clamp(320.0, 640.0),
          child: _ClusterSheet(
            items: items,
            repo: live,
            viewportWide: items.length > cluster.items.length,
            onOpen: (openItems, index) {
              Navigator.pop(ctx);
              _openMapMediaViewer(
                clusterItems: openItems,
                tappedIndex: index,
              );
            },
          ),
        );
      },
    );
    if (mounted) setState(() => _panelCluster = null);
    // Panel hiçbir şey açmadan kapandıysa kamerayı geri al (şimna sığdırma
    // yok ama snapshot yine temizlensin).
    _restoreClusterCameraIfPending();
  }

  void _restoreClusterCameraIfPending() {
    final snapshot = _clusterTapCameraSnapshot;
    _clusterTapCameraSnapshot = null;
    if (snapshot == null || !mounted) return;
    try {
      _map.moveAndRotate(snapshot.center, snapshot.zoom, snapshot.rotation);
    } catch (_) {}
  }

  /// Mevcut harita zoom’undaki GPS’li medya (yeniden eskiye).
  List<LibraryMedia> _mediaInMapViewport(MediaRepository repo) {
    try {
      final bounds = _map.camera.visibleBounds;
      final out = <LibraryMedia>[
        for (final m in _locatedForMap(repo))
          if (m.latLng != null && bounds.contains(m.latLng!)) m,
      ];
      out.sort((a, b) {
        final ta = a.takenAt ?? a.addedAt;
        final tb = b.takenAt ?? b.addedAt;
        return tb.compareTo(ta);
      });
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// Küme / pin’den aç: önce küme, o an haritada görünen tüm medya ile
  /// kaydır (kümeyi sığdırmak için haritayı daraltmadan ÖNCEki görünüm —
  /// bkz. [_clusterTapViewportSnapshot]).
  void _openMapMediaViewer({
    required List<LibraryMedia> clusterItems,
    required int tappedIndex,
  }) {
    if (clusterItems.isEmpty) return;
    final safeIndex = tappedIndex.clamp(0, clusterItems.length - 1);
    final tapped = clusterItems[safeIndex];
    final repo = context.read<MediaRepository>();
    final viewportSnapshot = _clusterTapViewportSnapshot;
    // _openCluster'ın kapanışta tekrar geri almaması için burada tüket.
    _clusterTapViewportSnapshot = null;

    // Frame sonrası: fit bittiyse viewport’taki komşular da listeye girer.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      var list = viewportSnapshot ?? _mediaInMapViewport(repo);
      if (list.isEmpty || !list.any((m) => m.id == tapped.id)) {
        list = List<LibraryMedia>.from(clusterItems);
      } else {
        // Kümedekiler viewport dışındaysa (padding) yine ekle.
        final ids = {for (final m in list) m.id};
        for (final m in clusterItems) {
          if (!ids.contains(m.id)) list.add(m);
        }
        list.sort((a, b) {
          final ta = a.takenAt ?? a.addedAt;
          final tb = b.takenAt ?? b.addedAt;
          return tb.compareTo(ta);
        });
      }
      final start = list.indexWhere((m) => m.id == tapped.id);
      await openMediaViewer(
        context,
        items: list,
        initialIndex: start < 0 ? 0 : start,
      );
      // Önizleme kapandı — haritayı kümeye zumlamadan önceki hâline döndür.
      _restoreClusterCameraIfPending();
    });
  }

  String _kindTitle(MediaKind kind) => switch (kind) {
    MediaKind.photo => 'Fotoğraflar',
    MediaKind.video => 'Telefon videoları',
    MediaKind.gopro => 'GoPro',
    MediaKind.drone => 'DJI / Drone videoları',
  };

  String _libraryStatus({
    required MediaRepository repo,
    required List<LibraryMedia> visible,
    required int clusterCount,
    required int missingCount,
  }) {
    final total = repo.items.length;
    final located = visible.where((m) => m.hasLocation).length;
    final buf = StringBuffer();
    if (visible.length != total && total > 0) {
      buf.write('Gösterilen ${visible.length} / ');
    }
    buf.write(
      "Toplam $total medya · $located GPS'li dosya · $clusterCount benzersiz konum",
    );
    if (missingCount > 0) {
      buf.write(' · $missingCount dosyada GPS yok');
    }
    return buf.toString();
  }

  void _toggleKind(MediaKind kind, bool on) {
    setState(() {
      if (on) {
        _kinds.add(kind);
      } else if (_kinds.length > 1) {
        _kinds.remove(kind);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<MediaRepository>();
    final settings = context.watch<AppSettings>();
    final s = S.of(settings);
    // Tarama / açılış taraması sürerken dondurulmuş pinler (GPS arka planda canlı).
    final clusters = (_busy || _autoScanRunning)
        ? _mapClusters
        : _safeClusters(repo);
    final missing = _missingOf(repo);
    final visible = _filtered(repo);
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final locatedCount = visible.where((m) => m.hasLocation).length;
    final visibleSources = repo.sources.where((s) => !s.hidden).length;
    final sourceCount = repo.sources.isEmpty
        ? '0'
        : '$visibleSources/${repo.sources.length}';

    final body = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): _busy
            ? () {}
            : _importFolder,
        const SingleActivator(LogicalKeyboardKey.escape): () {
          setState(() {
            _panelCluster = null;
            _places = [];
            _closeMenus();
            if (_showMissing) _showMissing = false;
          });
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: const Color(0xFF071018),
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: _showMissing
                      ? const ColoredBox(color: Color(0xFF071018))
                      : Row(
                          children: [
                            Expanded(
                              child: _buildMain(clusters, missing, repo),
                            ),
                            if (wide && _panelCluster != null) ...[
                              const VerticalDivider(width: 1),
                              SizedBox(
                                width: 360,
                                child: Builder(
                                  builder: (context) {
                                    final viewport =
                                        _clusterTapViewportSnapshot ??
                                            _panelCluster!.items;
                                    return _ClusterSheet(
                                      items: viewport,
                                      repo: repo,
                                      viewportWide: viewport.length >
                                          _panelCluster!.items.length,
                                      onClose: () {
                                        setState(() => _panelCluster = null);
                                        _restoreClusterCameraIfPending();
                                      },
                                      onOpen: (items, index) =>
                                          _openMapMediaViewer(
                                        clusterItems: items,
                                        tappedIndex: index,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                ),
                // Açılır kutulardan biri açıkken dışarı tıklayınca kapat.
                if (_sourcesOpen || _tracksOpen || _kindMenu != null)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() {
                        _sourcesOpen = false;
                        _tracksOpen = false;
                        _kindMenu = null;
                      }),
                      child: const ColoredBox(color: Color(0x33000000)),
                    ),
                  ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  bottom: _showMissing ? 0 : null,
                  child: Column(
                    mainAxisSize: _showMissing
                        ? MainAxisSize.max
                        : MainAxisSize.min,
                    children: [
                      _mapTopBar(
                        s: s,
                        settings: settings,
                        hasPins: clusters.isNotEmpty,
                        locatedCount: locatedCount,
                        missingCount: missing.length,
                        sourceCount: sourceCount,
                      ),
                      if (_sourcesOpen)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                          child: Material(
                            elevation: 8,
                            color: const Color(0xFF0A1C28),
                            borderRadius: BorderRadius.circular(12),
                            clipBehavior: Clip.antiAlias,
                            // Panel içi tıklamalar bariyere gitmesin.
                            child: GestureDetector(
                              onTap: () {},
                              child: _sourcesPanel(repo),
                            ),
                          ),
                        ),
                      if (_tracksOpen)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                          child: Material(
                            elevation: 8,
                            color: const Color(0xFF0A1C28),
                            borderRadius: BorderRadius.circular(12),
                            clipBehavior: Clip.antiAlias,
                            // Panel içi tıklamalar bariyere gitmesin.
                            child: GestureDetector(
                              onTap: () {},
                              child: _tracksPanel(),
                            ),
                          ),
                        ),
                      if (_kindMenu != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                          child: Material(
                            elevation: 8,
                            color: const Color(0xFF0A1C28),
                            borderRadius: BorderRadius.circular(12),
                            clipBehavior: Clip.antiAlias,
                            // Panel içi tıklamalar bariyere gitmesin.
                            child: GestureDetector(
                              onTap: () {},
                              child: _kindsPanel(
                                located: _kindMenu == 'located',
                                locatedItems:
                                    visible.where((m) => m.hasLocation),
                                missingItems: missing,
                              ),
                            ),
                          ),
                        ),
                      if (_showMissing)
                        Expanded(
                          child: Material(
                            color: const Color(0xFF071018),
                            child: _MissingList(
                              items: missing,
                              onOpen: (item) => openMediaViewer(
                                context,
                                items: missing,
                                initialIndex: missing.indexOf(item),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_busy ||
                    _gpsBgRunning ||
                    _autoScanRunning ||
                    _updateDownloading ||
                    (_status != null && _status!.isNotEmpty))
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: _statusChip(
                      repo: repo,
                      visible: visible,
                      clusterCount: clusters.length,
                      missingCount: missing.length,
                    ),
                  ),
                // Sağ alt: konumum (son birkaç günlük alan).
                if (!_showMissing)
                  Positioned(
                    right: 14,
                    bottom: (_busy ||
                            _gpsBgRunning ||
                            _autoScanRunning ||
                            _updateDownloading ||
                            (_status != null && _status!.isNotEmpty))
                        ? 78
                        : 20,
                    child: Material(
                      elevation: 4,
                      color: const Color(0xFF0A1C28),
                      shape: const CircleBorder(
                        side: BorderSide(color: Color(0xFF2EC4B6), width: 1.2),
                      ),
                      child: IconButton(
                        tooltip: 'Konumum (son günler)',
                        onPressed: _locating ? null : _goToMyLocation,
                        icon: _locating
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Color(0xFF2EC4B6),
                                ),
                              )
                            : const Icon(
                                Icons.my_location,
                                color: Color(0xFF2EC4B6),
                              ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    return wrapDropTarget(
      onDragging: (v) => setState(() => _dropping = v),
      onDrop: _onDrop,
      child: Stack(
        children: [
          body,
          if (_dropping)
            ColoredBox(
              color: const Color(0x88000000),
              child: Center(
                child: Text(
                  s.dropHint,
                  style: const TextStyle(fontSize: 20, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _mapTopBar({
    required S s,
    required AppSettings settings,
    required bool hasPins,
    required int locatedCount,
    required int missingCount,
    required String sourceCount,
  }) {
    return Material(
      color: const Color(0xFF050E16),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: s.appName,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        height: 1.05,
                        letterSpacing: -0.4,
                      ),
                      children: [
                        TextSpan(
                          text: '  v$appVersion',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _TopIcon(
                  tooltip: s.settings,
                  icon: Icons.settings_outlined,
                  onPressed: _busy
                      ? null
                      : () => openSettingsSheet(
                          context,
                          onCheckUpdate: supportsInAppUpdate
                              ? () => _checkForUpdates(manual: true)
                              : null,
                        ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${s.developedBy}: $appDeveloperName',
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
            if (!_busy) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  _TopIcon(
                    tooltip: s.sources,
                    selected: _sourcesOpen,
                    icon: Icons.folder_outlined,
                    badge: sourceCount,
                    onPressed: () => setState(() {
                      _sourcesOpen = !_sourcesOpen;
                      if (_sourcesOpen) {
                        _tracksOpen = false;
                        _kindMenu = null;
                      }
                    }),
                  ),
                  _TopIcon(
                    tooltip: 'İzler (GPX)',
                    selected: _tracksOpen,
                    icon: Icons.route_outlined,
                    badge: '${context.watch<TrackRepository>().tracks.length}',
                    onPressed: () => setState(() {
                      _tracksOpen = !_tracksOpen;
                      if (_tracksOpen) {
                        _sourcesOpen = false;
                        _kindMenu = null;
                      }
                    }),
                  ),
                  _TopIcon(
                    tooltip: s.gpsLocated,
                    selected: !_showMissing && _kindMenu == 'located',
                    icon: Icons.location_on_outlined,
                    badge: '$locatedCount',
                    onPressed: () => setState(() {
                      _showMissing = false;
                      _panelCluster = null;
                      _sourcesOpen = false;
                      _tracksOpen = false;
                      _kindMenu = _kindMenu == 'located' ? null : 'located';
                    }),
                  ),
                  _TopIcon(
                    tooltip: s.noLocation,
                    selected: _showMissing,
                    icon: Icons.location_off_outlined,
                    badge: '$missingCount',
                    onPressed: () => setState(() {
                      _panelCluster = null;
                      _sourcesOpen = false;
                      _tracksOpen = false;
                      if (_showMissing) {
                        _showMissing = false;
                        _kindMenu = null;
                      } else {
                        _showMissing = true;
                        _kindMenu = 'missing';
                      }
                    }),
                  ),
                  _TopIcon(
                    tooltip: s.mapLayers,
                    icon: Icons.layers_outlined,
                    onPressed: () => openMapLayerSheet(context),
                  ),
                  _TopIcon(
                    tooltip: s.fitAll,
                    icon: Icons.zoom_out_map,
                    onPressed:
                        hasPins ||
                            context
                                .read<TrackRepository>()
                                .visibleTracks
                                .isNotEmpty
                        ? () => _fitVisible(includeTracks: true)
                        : null,
                  ),
                  _TopIcon(
                    tooltip: s.help,
                    icon: Icons.help_outline,
                    onPressed: () => openHelpSheet(context),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusChip({
    required MediaRepository repo,
    required List<LibraryMedia> visible,
    required int clusterCount,
    required int missingCount,
  }) {
    final s = S.of(context.watch<AppSettings>());
    final active =
        _busy || _gpsBgRunning || _autoScanRunning || _updateDownloading;
    final canCancel = _busy || _gpsBgRunning;
    final text = _updateDownloading
        ? 'Güncelleme yapılıyor… ${_updateDownloadProgress != null ? '%${(_updateDownloadProgress! * 100).floor()}' : ''}'
        : active
        ? (_status ?? 'Dosyalar aranıyor…')
        : (_status ??
              _libraryStatus(
                repo: repo,
                visible: visible,
                clusterCount: clusterCount,
                missingCount: missingCount,
              ));
    return Material(
      elevation: 8,
      color: const Color(0xF00A1C28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: active
              ? const Color(0xFF2EC4B6)
              : Colors.white.withValues(alpha: 0.22),
          width: active ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            if (active) ...[
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: Color(0xFF2EC4B6),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.25,
                  color: Colors.white.withValues(alpha: active ? 0.95 : 0.88),
                ),
              ),
            ),
            if (canCancel)
              FilledButton(
                onPressed: () {
                  _cancel = true;
                  if (mounted) {
                    setState(() => _status = 'İptal ediliyor… (hemen)');
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFF7A59),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  minimumSize: const Size(72, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(s.cancel),
              )
            else if (_status != null)
              IconButton(
                icon: const Icon(Icons.close, size: 16),
                onPressed: () => setState(() => _status = null),
              ),
          ],
        ),
      ),
    );
  }

  /// Yüklü kaynağı elle yenile (klasörü yeniden tara / galeri-telefon tekrar seç).
  Future<void> _refreshSource(MediaSource source) async {
    if (_busy) return;
    setState(_closeMenus);

    final root = source.rootPath?.trim();
    if (root != null && root.isNotEmpty) {
      if (!await _ensureAndroidMediaAccess()) return;
      setState(() {
        _beginBusy();
        _status = '"${source.label}" yeniden taranıyor…';
      });
      try {
        final result = await scanMediaDirectory(
          root,
          folderName: source.label,
          onProgress: (n, _) {
            if (mounted && !_cancel) {
              setState(() => _status = '"${source.label}"… $n medya');
            }
          },
          isCancelled: () => _cancel,
        );
        if (!mounted) return;
        if (_cancel) {
          setState(() {
            _endBusy();
            _status = result.items.isEmpty
                ? 'Tarama iptal edildi.'
                : 'Tarama iptal · ${result.items.length} bulundu, eklenmedi';
          });
          return;
        }
        if (result.items.isEmpty) {
          setState(() {
            _endBusy();
            _status = '"${source.label}" içinde yeni medya yok.';
          });
          return;
        }
        final repo = context.read<MediaRepository>();
        await repo.ensureSource(
          id: source.id,
          label: source.label,
          rootPath: root,
        );
        // Kayıtlı dosyaları atla — yalnızca yeni / boyut değişmiş olanları oku.
        final fresh = <FolderMediaRef>[];
        var skippedKnown = 0;
        for (final f in result.items) {
          final rel = f.relativePath ?? f.name;
          final existing = repo.findByIndex(
            sourceId: source.id,
            relativePath: rel,
            size: f.size,
          );
          if (existing != null) {
            skippedKnown++;
            continue;
          }
          fresh.add(f);
        }
        if (fresh.isEmpty) {
          setState(() {
            _endBusy();
            _status =
                '"${source.label}": yeni yok · $skippedKnown kayıtlı atlandı';
          });
          return;
        }
        setState(
          () => _status =
              '"${source.label}": ${fresh.length} yeni · $skippedKnown atlandı…',
        );
        await _ingest(fresh, source: source, bulkMode: true);
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _endBusy();
          _status = 'Yeniden tarama: $e';
        });
        return;
      }
      if (mounted) setState(_endBusy);
      return;
    }

    if (source.id == gallerySourceId || source.label == 'Galeri') {
      await _importGallery();
      return;
    }
    if (source.id == 'favorites_web' || source.label == 'Favoriler') {
      await _importFavorites();
      return;
    }
    if (source.id == phoneSourceId ||
        source.label == 'Telefon (tümü)' ||
        source.label == 'Tüm telefon') {
      await _importEntirePhone();
      return;
    }
    final albumId = phoneAlbumIdFromSourceId(source.id);
    if (albumId != null) {
      await _importPhoneAlbum(
        albumId: albumId,
        albumName: source.label,
        sourceId: source.id,
      );
      return;
    }
    final photoFolderId = phonePhotoFolderIdFromSourceId(source.id);
    if (photoFolderId != null) {
      await _importPhonePhotoFolder(
        folderId: photoFolderId,
        folderName: source.label,
        sourceId: source.id,
      );
      return;
    }

    // Drive / etiketli kaynak — aynı akışı tekrar aç.
    if (source.label.toLowerCase().contains('drive') ||
        source.label.toLowerCase().contains('google')) {
      await _importGoogleDrive();
      return;
    }

    setState(
      () => _status =
          '"${source.label}" için alttan yeniden ekleyin (klasör / medya).',
    );
  }

  Widget _sourcesPanel(MediaRepository repo) {
    // Platforma göre medya ekleme — GPX bu panelde yok (İzler menüsü).
    final addButtons = <Widget>[
      if (hostIsAndroid) ...[
        FilledButton.tonal(
          onPressed: _busy
              ? null
              : () {
                  setState(_closeMenus);
                  _importFolder();
                },
          child: const Text('Klasör'),
        ),
        FilledButton.tonal(
          onPressed: _busy
              ? null
              : () {
                  setState(_closeMenus);
                  _importGallery();
                },
          child: const Text('Galeri (foto/video)'),
        ),
        FilledButton.tonal(
          onPressed: _busy
              ? null
              : () {
                  setState(_closeMenus);
                  _importEntirePhone();
                },
          child: const Text('Tüm telefon'),
        ),
      ] else if (hostIsAppleWeb || hostIsIOS) ...[
        FilledButton.tonal(
          onPressed: _busy
              ? null
              : () {
                  // Menüyü kapatmayı pick’ten sonraya bırak — Safari jesti.
                  _importFolder();
                },
          child: const Text('Klasör / disk (Dosyalar)'),
        ),
        if (hostIsIOS)
          FilledButton.tonal(
            onPressed: _busy
                ? null
                : () {
                    setState(_closeMenus);
                    _importMultipleMediaFiles();
                  },
            child: const Text('MP4 / foto seç'),
          ),
        FilledButton.tonal(
          onPressed: _busy
              ? null
              : () {
                  setState(_closeMenus);
                  _importGallery();
                },
          child: const Text('Galeri (foto/video)'),
        ),
        if (hostIsIOS) ...[
          FilledButton.tonal(
            onPressed: _busy
                ? null
                : () {
                    setState(_closeMenus);
                    _importEntirePhone();
                  },
            child: const Text('Tüm fotoğraflar'),
          ),
          FilledButton.tonal(
            onPressed: _busy
                ? null
                : () {
                    setState(_closeMenus);
                    _importPhoneAlbum();
                  },
            child: const Text('Albüm seç'),
          ),
          FilledButton.tonal(
            onPressed: _busy
                ? null
                : () {
                    setState(_closeMenus);
                    _importPhonePhotoFolder();
                  },
            child: const Text('Fotoğraf klasörü seç'),
          ),
        ],
      ] else if (kIsWeb) ...[
        FilledButton.tonal(
          onPressed: _busy
              ? null
              : () {
                  _importFolder();
                },
          child: const Text('Klasör'),
        ),
        FilledButton.tonal(
          onPressed: _busy
              ? null
              : () {
                  setState(_closeMenus);
                  _importGallery();
                },
          child: const Text('Galeri (foto/video)'),
        ),
      ] else if (_isDesktop) ...[
        FilledButton.tonal(
          onPressed: _busy
              ? null
              : () {
                  setState(_closeMenus);
                  _importFolder();
                },
          child: const Text('Klasör'),
        ),
      ] else if (!kIsWeb) ...[
        FilledButton.tonal(
          onPressed: _busy
              ? null
              : () {
                  setState(_closeMenus);
                  _importGallery();
                },
          child: const Text('Galeri (foto/video)'),
        ),
      ],
      FilledButton.tonal(
        onPressed: _busy
            ? null
            : () {
                setState(_closeMenus);
                _importGoogleDrive();
              },
        child: const Text('Google Drive (dosya)'),
      ),
    ];

    final emptyHint = hostIsAndroid
        ? 'Google Foto medyası telefonda: Tüm telefon / Galeri. '
              'Drive = drive.google.com dosyaları (Fotoğraflar değil). '
              'GPX: üstteki rota (İzler) ikonu.'
        : hostIsIOS
        ? 'Üstteki klasör ikonu → Kaynaklar. '
              '«Tüm fotoğraflar» = kütüphane tamamı. '
              '«Albümler» = tek albüm. '
              '«Fotoğraf klasörleri» = Fotoğraflar uygulamasındaki klasörler '
              '(çoğu telefonda azdır). '
              'Harici disk/DCIM: «Klasör / disk (Dosyalar)». '
              'Uzun tarama: uygulamayı açık tut; kısa süre başka uygulamaya '
              'geçsen de devam eder, uzun süre kapalı kalırsa dönünce sürer.'
        : (hostIsAppleWeb
              ? 'Harici disk: «Klasör / disk (Dosyalar)» — tüm disk kökünü değil '
                  'DCIM / GoPro / Camera alt klasörünü seçin (iOS 18.4+). '
                  'Kök seçmek (yüzlerce GB) Safari’de uzun sürer. GPX klasörden gelir.'
              : (_isDesktop
                    ? 'Medya: Klasör veya Drive dosyaları. GPX: rota ikonu.'
                    : 'Medya: Galeri veya Drive dosyaları. GPX: rota ikonu.'));

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 340),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        children: [
          if (repo.sources.isEmpty)
            Text(
              emptyHint,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ),
          for (final source in repo.sources)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                !repo.isSourceMounted(source)
                    ? Icons.usb_off_outlined
                    : source.hidden
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              title: Text(source.label, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                [
                  '${repo.items.where((m) => m.sourceId == source.id).length} medya',
                  if (source.isRemovableVolume)
                    repo.isSourceMounted(source) ? 'bağlı' : 'çıkarıldı',
                ].join(' · '),
              ),
              onTap: () => repo.setSourceHidden(source.id, !source.hidden),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Yeniden tara',
                    onPressed: _busy ? null : () => _refreshSource(source),
                    icon: const Icon(Icons.sync),
                  ),
                  IconButton(
                    tooltip: 'Sil',
                    onPressed: _busy
                        ? null
                        : () => repo.removeSource(source.id),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(
            hostIsAndroid
                ? 'Ekle (medya — GPX değil)'
                : (hostIsAppleWeb || hostIsIOS)
                ? 'Ekle (klasör=Dosyalar/disk; GPX klasörden gelir)'
                : 'Ekle',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: addButtons),
        ],
      ),
    );
  }

  Widget _tracksPanel() {
    final tracksRepo = context.watch<TrackRepository>();
    final tracks = tracksRepo.tracks;
    final visibleCount = tracks.where((t) => t.visible).length;
    final allVisible = tracks.isNotEmpty && visibleCount == tracks.length;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 460),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'İzler (GPX / KML)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Kapat',
                  onPressed: () => setState(() => _tracksOpen = false),
                  icon: const Icon(Icons.close, size: 20),
                ),
              ],
            ),
          ),
          if (tracks.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    selected: allVisible,
                    avatar: Icon(
                      allVisible
                          ? Icons.check_box
                          : Icons.check_box_outline_blank,
                      size: 18,
                    ),
                    label: Text(
                      allVisible ? 'Tümü (haritada)' : 'Tümü',
                    ),
                    onSelected: (_) async {
                      if (allVisible) {
                        await tracksRepo.setOnlyVisible(const []);
                      } else {
                        await tracksRepo.setOnlyVisible(null);
                      }
                      if (mounted) setState(() {});
                    },
                  ),
                  Text(
                    '$visibleCount/${tracks.length} haritada',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Medya pinleri',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      FilterChip(
                        selected: _trackMediaFilter == _TrackMediaFilter.all,
                        label: const Text('Tüm medya'),
                        onSelected: (_) => setState(
                          () => _trackMediaFilter = _TrackMediaFilter.all,
                        ),
                      ),
                      FilterChip(
                        selected:
                            _trackMediaFilter == _TrackMediaFilter.onTracks,
                        label: const Text('İz üzerindeki'),
                        tooltip:
                            'Yakın (~2.5 km) veya iz zamanındaki medya; '
                            'GPS’siz GoPro iz saatine yerleştirilir',
                        onSelected: (_) => setState(
                          () => _trackMediaFilter = _TrackMediaFilter.onTracks,
                        ),
                      ),
                      FilterChip(
                        selected:
                            _trackMediaFilter == _TrackMediaFilter.hidden,
                        label: const Text('Medya gizle'),
                        onSelected: (_) => setState(
                          () => _trackMediaFilter = _TrackMediaFilter.hidden,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const Divider(height: 1),
          Flexible(
            child: tracks.isEmpty
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Text(
                      hostIsAppleWeb || hostIsIOS
                          ? 'GPX ekleyin: Dosyalar → Browse → Google Drive. '
                                'Uzantı (.gpx) olmasa da yüklenir. Fotoğraflar değil.'
                          : hostIsAndroid
                          ? 'GPX ekleyin: Dosyalar / Drive / İndirilenler. '
                                'Uzantı olmasa da içerik tanınır. Galeri (foto) değil.'
                          : 'GPX, KML veya KMZ ekleyin. Uzantı olmasa da GPX içeriği tanınır.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                    itemCount: tracks.length,
                    itemBuilder: (context, i) {
                      final t = tracks[i];
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        value: t.visible,
                        secondary: IconButton(
                          tooltip: 'Sil',
                          icon: const Icon(Icons.delete_outline, size: 20),
                          onPressed: _busy
                              ? null
                              : () async {
                                  await tracksRepo.remove(t.id);
                                  if (mounted) setState(() {});
                                },
                        ),
                        title: Text(t.name, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          () {
                            final ms = trackSortEpochMs(t);
                            final date = ms > 0
                                ? DateFormat('d MMM yyyy').format(
                                    DateTime.fromMillisecondsSinceEpoch(ms)
                                        .toLocal(),
                                  )
                                : null;
                            final parts = <String>[
                              if (date != null) date,
                              '${t.pointCount ?? t.points.length} nokta',
                              t.visible ? 'haritada' : 'gizli',
                            ];
                            return parts.join(' · ');
                          }(),
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                        onChanged: (v) async {
                          await tracksRepo.setVisible(t.id, v == true);
                          if (mounted) setState(() {});
                        },
                      );
                    },
                  ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  hostIsAppleWeb || hostIsIOS
                      ? 'Dosyalar → Browse → Drive. Uzantısız kayıtlar da olur (Fotoğraflar değil).'
                      : hostIsAndroid
                      ? 'Drive / İndirilenler — uzantı olmasa da GPX tanınır (Galeri değil).'
                      : 'Uzantı olmasa da GPX/KML içeriği tanınır.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonal(
                    onPressed: _busy ? null : _importTracks,
                    child: const Text('GPX / KML ekle (çoklu)'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kindsPanel({
    required bool located,
    required Iterable<LibraryMedia> locatedItems,
    required List<LibraryMedia> missingItems,
  }) {
    final pool = located ? locatedItems : missingItems;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            located
                ? S.of(context.watch<AppSettings>()).gpsLocated
                : S.of(context.watch<AppSettings>()).noLocation,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final kind in MediaKind.values)
                FilterChip(
                  selected: _kinds.contains(kind),
                  label: Text(
                    '${_kindTitle(kind)} ${pool.where((m) => m.kind == kind).length}',
                  ),
                  onSelected: (on) => _toggleKind(kind, on),
                ),
            ],
          ),
          if (!located && missingItems.isNotEmpty) ...[
            const SizedBox(height: 8),
            Builder(
              builder: (context) {
                final pending = missingItems
                    .where((m) => !m.gpsDeepTried)
                    .length;
                final tried = missingItems.length - pending;
                final kindBits = <String>[
                  for (final k in MediaKind.values)
                    if (_kinds.contains(k))
                      '${missingItems.where((m) => m.kind == k && !m.gpsDeepTried).length} ${_kindTitle(k)}',
                ];
                final scope = kindBits.where((s) => !s.startsWith('0 ')).join(' · ');
                final label = pending == 0 && tried > 0
                    ? 'Yeniden dene (seçili türler denenmiş — uzun bas)'
                    : tried > 0
                    ? 'Seçili türlerde GPS dene ($scope · $tried atlanır)'
                    : scope.isEmpty
                    ? S.of(context.read<AppSettings>()).retryMissing
                    : 'Seçili türlerde GPS dene ($scope)';
                return Tooltip(
                  message:
                      'Chip’lerle tür seçin (yalnız GoPro vb.). Kısa: denenmemişler · Uzun: zorla',
                  child: GestureDetector(
                    onLongPress: (_busy || _gpsBgRunning)
                        ? null
                        : () => _retryMissingGps(forceAll: true),
                    child: TextButton.icon(
                      onPressed: (_busy || _gpsBgRunning)
                          ? null
                          : () => _retryMissingGps(forceAll: false),
                      icon: const Icon(Icons.refresh, size: 18),
                      label: Text(label),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMain(
    List<LocationCluster> clusters,
    List<LibraryMedia> missing,
    MediaRepository repo,
  ) {
    final trackRepo = context.watch<TrackRepository>();
    final visibleTracks = trackRepo.visibleTracksList;
    final mapMarkers = _mapMarkersFor(clusters, repo);
    return Stack(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final minZ = _minZoomForFullWorldWidth(constraints.biggest);
            return FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: _worldCenter,
                initialZoom: math.max(2.4, minZ + 0.3),
                minZoom: minZ,
                // Merkez dünyada kalsın; kenar kilidi yok — dikey telefonda
                // üst/alt (kutup) kesilerek tam boylam (tüm dünya yatay)
                // görünsün. Pan her zoom’da açık.
                cameraConstraint: _worldCenterConstraint,
                onMapEvent: _onMapEvent,
                // İz çizgisinin herhangi bir noktasına dokununca ismini
                // aç/kapa — etiket tıklanan noktada, ekran içinde kalır.
                onTap: (_, latlng) {
                  final hits = _trackHitNotifier.value?.hitValues;
                  if (hits == null || hits.isEmpty) {
                    if (_trackNameLabel == null) return;
                    setState(() => _trackNameLabel = null);
                    return;
                  }
                  final id = hits.first;
                  MapTrack? found;
                  for (final t in visibleTracks) {
                    if (t.id == id) {
                      found = t;
                      break;
                    }
                  }
                  final track = found;
                  if (track == null) return;
                  setState(() {
                    if (_trackNameLabel?.id == id) {
                      _trackNameLabel = null;
                    } else {
                      _trackNameLabel = (
                        id: id,
                        name: track.name,
                        point: latlng,
                      );
                    }
                  });
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: context.watch<AppSettings>().mapUrlTemplate,
                  userAgentPackageName: 'com.medyaatlas.app',
                ),
                _TrackLinesLayer(
                  tracks: visibleTracks,
                  hitNotifier: _trackHitNotifier,
                ),
                // Pan/zoom sırasında ısı pinlerini çizme — ANR / kilitlenme.
                // ValueListenableBuilder: her pan karesinde yalnızca bu dar
                // widget yeniden kurulur, tüm ekran değil.
                ValueListenableBuilder<bool>(
                  valueListenable: _mapInteracting,
                  builder: (context, interacting, _) => interacting
                      ? const SizedBox.shrink()
                      : MarkerLayer(markers: mapMarkers.heat),
                ),
                _TrackBadgeLayer(
                  tracks: visibleTracks,
                  selectedTrackId: _trackNameLabel?.id,
                  onTap: (id, anchor) {
                    MapTrack? found;
                    for (final t in visibleTracks) {
                      if (t.id == id) {
                        found = t;
                        break;
                      }
                    }
                    final track = found;
                    if (track == null) return;
                    setState(() {
                      if (_trackNameLabel?.id == id) {
                        _trackNameLabel = null;
                      } else {
                        _trackNameLabel = (
                          id: id,
                          name: track.name,
                          point: anchor,
                        );
                      }
                    });
                  },
                ),
                MarkerLayer(markers: mapMarkers.selected),
              ],
            );
          },
        ),
        if (_trackNameLabel != null)
          _ClampedTrackNameLabel(
            mapController: _map,
            point: _trackNameLabel!.point,
            name: _trackNameLabel!.name,
            onTap: () => setState(() => _trackNameLabel = null),
          ),
        if (_places.isNotEmpty)
          Positioned(
            left: 12,
            right: 12,
            top: 8,
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(8),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final p in _places)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.place_outlined),
                      title: Text(p.label, maxLines: 2),
                      onTap: () => _goToPlace(p),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  void _onMapEvent(MapEvent event) {
    // Hareket / zoom / fling — ısı pinlerini geçici gizle.
    final busy = event is MapEventMoveStart ||
        event is MapEventMove ||
        event is MapEventFlingAnimationStart ||
        event is MapEventFlingAnimation ||
        event is MapEventRotateStart ||
        event is MapEventDoubleTapZoomStart ||
        event is MapEventScrollWheelZoom;
    if (!busy) return;
    _mapIdleTimer?.cancel();
    if (!_mapInteracting.value && mounted) {
      _mapInteracting.value = true;
    }
    _mapIdleTimer = Timer(const Duration(milliseconds: 220), () {
      if (!mounted || !_mapInteracting.value) return;
      _mapInteracting.value = false;
    });
  }

  ({List<Marker> heat, List<Marker> selected}) _mapMarkersFor(
    List<LocationCluster> clusters,
    MediaRepository repo,
  ) {
    final selectedId = _panelCluster?.id;
    if (_heatMarkerCache.isNotEmpty &&
        _markerCacheClusterLen == clusters.length &&
        _markerCacheSelectedId == selectedId &&
        identical(clusters, _clusterCache)) {
      return (heat: _heatMarkerCache, selected: _selectedPinCache);
    }
    final heat = <Marker>[];
    final selected = <Marker>[];
    for (final cluster in clusters) {
      final lat = cluster.latitude;
      final lng = cluster.longitude;
      if (!lat.isFinite || !lng.isFinite) continue;
      if (lat.abs() > 90 || lng.abs() > 180) continue;
      final isSelected = cluster.id == selectedId;
      if (isSelected) {
        selected.add(
          Marker(
            point: LatLng(lat, lng),
            width: 56,
            height: 68,
            alignment: Alignment.bottomCenter,
            child: GestureDetector(
              onTap: () => _openCluster(cluster),
              child: PhotoMapPin(
                item: coverMediaOf(cluster.items),
                repo: repo,
                count: cluster.items.length,
              ),
            ),
          ),
        );
        continue;
      }
      final n = cluster.items.length;
      final markerSize = HeatBlob.markerSizeFor(n);
      heat.add(
        Marker(
          point: LatLng(lat, lng),
          width: markerSize,
          height: markerSize,
          child: GestureDetector(
            onTap: () => _openCluster(cluster),
            behavior: HitTestBehavior.opaque,
            child: HeatBlob(count: n),
          ),
        ),
      );
    }
    _heatMarkerCache = heat;
    _selectedPinCache = selected;
    _markerCacheClusterLen = clusters.length;
    _markerCacheSelectedId = selectedId;
    return (heat: heat, selected: selected);
  }
}

class _TopIcon extends StatelessWidget {
  const _TopIcon({
    required this.tooltip,
    required this.icon,
    this.badge,
    this.selected = false,
    this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final String? badge;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? const Color(0xFF2EC4B6)
        : Colors.white.withValues(alpha: 0.85);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Badge(
        isLabelVisible: badge != null && badge != '0' && badge != '0/0',
        label: Text(
          badge ?? '',
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
        ),
        backgroundColor: const Color(0xFFFF7A59),
        child: Icon(icon, color: color),
      ),
    );
  }
}

class _MissingList extends StatelessWidget {
  const _MissingList({required this.items, required this.onOpen});

  final List<LibraryMedia> items;
  final ValueChanged<LibraryMedia> onOpen;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Center(child: Text('Konumu olmayan medya yok.'));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(
            'GPS yok · ${items.length} medya',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: items.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final item = items[i];
              final repo = context.read<MediaRepository>();
              return ListTile(
                leading: SizedBox(
                  width: 56,
                  height: 56,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: _Thumb(item: item, repo: repo),
                  ),
                ),
                title: Text(item.name, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  kindLabel(item.kind, en: false),
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => onOpen(item),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ClusterSheet extends StatelessWidget {
  const _ClusterSheet({
    required this.items,
    required this.repo,
    required this.onOpen,
    this.onClose,
    this.viewportWide = false,
  });

  final List<LibraryMedia> items;
  final MediaRepository repo;
  final void Function(List<LibraryMedia> items, int index) onOpen;
  final VoidCallback? onClose;
  /// true: liste tıklanan kümeden geniş — haritada o an görünen tüm medya.
  final bool viewportWide;

  @override
  Widget build(BuildContext context) {
    final groups = groupMediaByDay(items);
    final range = mediaDateRangeLabel(items);
    // Düz indeks: tüm öğeler yeniden eskiye (gruplarla aynı sıra).
    final flat = [for (final g in groups) ...g.items];

    return ColoredBox(
      color: const Color(0xFF0A1C28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mediaCountLabel(items),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      Builder(
                        builder: (context) {
                          final sub = [
                            if (viewportWide) 'Haritada görünen',
                            if (range != null) range,
                          ].join(' · ');
                          if (sub.isEmpty) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              sub,
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.white.withValues(alpha: 0.6),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                if (onClose != null)
                  IconButton(
                    tooltip: 'Kapat',
                    onPressed: onClose,
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: items.isEmpty
                ? const Center(child: Text('Bu görünümde medya yok.'))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                    itemCount: groups.length,
                    itemBuilder: (context, gi) {
                      final g = groups[gi];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding:
                                EdgeInsets.fromLTRB(4, gi == 0 ? 4 : 14, 4, 8),
                            child: Text(
                              g.title,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 6,
                              crossAxisSpacing: 6,
                            ),
                            itemCount: g.items.length,
                            itemBuilder: (context, i) {
                              final item = g.items[i];
                              final flatIndex = flat.indexOf(item);
                              return GestureDetector(
                                onTap: () => onOpen(
                                  flat,
                                  flatIndex < 0 ? 0 : flatIndex,
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: _Thumb(item: item, repo: repo),
                                ),
                              );
                            },
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Grid/pin cells are a fraction of the screen width (3-column grid) -
/// decode far below the original multi-MP photo so a library of thousands
/// of thumbnails doesn't drag in full-resolution bitmaps.
const _kGridCacheWidth = 480;

class _Thumb extends StatelessWidget {
  const _Thumb({required this.item, required this.repo});

  final LibraryMedia item;
  final MediaRepository repo;

  @override
  Widget build(BuildContext context) {
    if (item.isVideo) {
      return _VideoThumbCached(item: item, repo: repo);
    }
    // Web: eski oturumdan kalma blob: yolu şekli hâlâ geçerli görünür ama
    // sayfa kapanınca ölür — mevcut oturumdan doğrula/tazele.
    if (kIsWeb) {
      return FutureBuilder<String?>(
        future: repo.resolvePlayableUrl(item),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const ColoredBox(color: Color(0xFF1A2A36));
          }
          final fromSession = photoFromPath(
            snap.data,
            fit: BoxFit.cover,
            cacheWidth: _kGridCacheWidth,
          );
          if (fromSession != null) return fromSession;
          return _thumbBytesFallback(item: item, repo: repo);
        },
      );
    }
    // Web: blob (HEIC dahil Safari img). Hive’daki HEIC baytını Image.memory’ye verme.
    final fromDisk = photoFromPath(
      item.localPath,
      fit: BoxFit.cover,
      cacheWidth: _kGridCacheWidth,
    );
    if (fromDisk != null) return fromDisk;
    return _thumbBytesFallback(item: item, repo: repo);
  }

  Widget _thumbBytesFallback({
    required LibraryMedia item,
    required MediaRepository repo,
  }) {
    final cached = repo.cachedBytes(item.id);
    if (cached != null &&
        cached.isNotEmpty &&
        looksLikeJpeg(cached) &&
        !looksLikeHeic(cached)) {
      return OrientedMemoryImage(
        cached,
        fit: BoxFit.cover,
        cacheWidth: _kGridCacheWidth,
      );
    }
    return FutureBuilder(
      future: repo.bytesOf(item.id),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const ColoredBox(
            color: Color(0xFF1A2A36),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final bytes = snap.data;
        if (bytes == null ||
            bytes.isEmpty ||
            looksLikeHeic(bytes) ||
            !looksLikeJpeg(bytes)) {
          return const ColoredBox(
            color: Color(0xFF1A2A36),
            child: Icon(Icons.photo_outlined, color: Colors.white54),
          );
        }
        return OrientedMemoryImage(
          bytes,
          fit: BoxFit.cover,
          cacheWidth: _kGridCacheWidth,
        );
      },
    );
  }
}

/// Tarama sırasında kaydedilen JPEG; yoksa bir kez çıkarır (video_player yok).
class _VideoThumbCached extends StatefulWidget {
  const _VideoThumbCached({required this.item, required this.repo});

  final LibraryMedia item;
  final MediaRepository repo;

  @override
  State<_VideoThumbCached> createState() => _VideoThumbCachedState();
}

class _VideoThumbCachedState extends State<_VideoThumbCached> {
  Uint8List? _bytes;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _VideoThumbCached oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      _bytes = null;
      _loading = true;
      _load();
    }
  }

  Future<void> _load() async {
    // Web: video önizleme için dosya/player okuma yok (3 video = ciddi gecikme).
    if (kIsWeb) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final cached =
        widget.repo.cachedBytes(widget.item.id) ??
        await widget.repo.bytesOf(widget.item.id);
    if (cached != null && cached.isNotEmpty && looksLikeJpeg(cached)) {
      if (mounted) {
        setState(() {
          _bytes = cached;
          _loading = false;
        });
      }
      return;
    }
    final extracted = await extractVideoPreviewBytes(
      localPath: widget.item.localPath,
      relativePath: widget.item.relativePath,
    );
    if (extracted != null && extracted.isNotEmpty) {
      await widget.repo.putPreviewBytes(widget.item.id, extracted);
      if (mounted) {
        setState(() {
          _bytes = extracted;
          _loading = false;
        });
      }
      return;
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(
            bytes,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            cacheWidth: _kGridCacheWidth,
            errorBuilder: (_, error, stack) => _webOrPathThumb(),
          ),
          const Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: EdgeInsets.all(4),
              child: Icon(
                Icons.play_circle_fill,
                size: 22,
                color: Colors.white70,
              ),
            ),
          ),
        ],
      );
    }
    if (_loading) {
      return const ColoredBox(
        color: Colors.black26,
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    return _webOrPathThumb();
  }

  Widget _webOrPathThumb() {
    if (kIsWeb) {
      return ColoredBox(
        color: const Color(0xFF1A2A36),
        child: Center(
          child: Icon(kindVideoIcon(widget.item.kind), color: Colors.white54),
        ),
      );
    }
    return VideoThumb(
      path: widget.item.localPath,
      kind: widget.item.kind,
      resolveUrl: () => widget.repo.resolvePlayableUrl(widget.item),
    );
  }
}

/// İz çizgileri — RideAtlas gibi pan/zoom’da yeniden kurulmaz (ANR yok).
///
/// [MapCamera] dinlenmez: zoom her karede tüm GPX noktalarını yeniden
/// LatLng/Polyline yapınca Android «yanıt vermiyor» veriyordu.
class _TrackLinesLayer extends StatefulWidget {
  const _TrackLinesLayer({required this.tracks, required this.hitNotifier});

  final List<MapTrack> tracks;
  final LayerHitNotifier<String> hitNotifier;

  @override
  State<_TrackLinesLayer> createState() => _TrackLinesLayerState();
}

class _TrackLinesLayerState extends State<_TrackLinesLayer> {
  List<Polyline<String>> _polylines = const [];

  @override
  void initState() {
    super.initState();
    _rebuildPolylines();
  }

  @override
  void didUpdateWidget(covariant _TrackLinesLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameTrackRefs(oldWidget.tracks, widget.tracks)) {
      _rebuildPolylines();
    }
  }

  bool _sameTrackRefs(List<MapTrack> a, List<MapTrack> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  /// RideAtlas'ta olduğu gibi TEK sadeleştirme katmanı: iz zaten depolama
  /// aşamasında (track_parse.dart, mesafe-inceltme + köşe koruma) makul bir
  /// tavana indirilmiş durumda — burada onun üstüne ikinci, iz sayısına
  /// bölünen bir tavan daha koymak yanlıştı (30 iz açıkken tavan 500'e
  /// düşüyor, eski kaba algoritmayla aynı sonucu veriyordu). PolylineLayer
  /// zaten zoom'a göre kendi (simplificationTolerance) ek sadeleştirmesini
  /// çizim anında yapıyor; burada sadece geçersiz GPS'i eleriz.
  void _rebuildPolylines() {
    final polylines = <Polyline<String>>[];
    var colorIndex = 0;
    for (final track in widget.tracks) {
      final pts = <LatLng>[
        for (final p in track.points)
          if (isValidGps(p.latitude, p.longitude)) p.latLng,
      ];
      if (pts.length < 2) continue;
      polylines.add(
        Polyline<String>(
          points: pts,
          strokeWidth: 4.5,
          color: _trackColor(colorIndex++),
          borderStrokeWidth: 2.5,
          borderColor: const Color(0xE0121C28),
          hitValue: track.id,
        ),
      );
    }
    _polylines = polylines;
  }

  /// Altın açı (137.5°) ile döngü — art arda gelen izler bile renk
  /// çemberinde birbirinden uzak kalır, 30+ iz aynı anda açıkken de
  /// karışmaz. Tek iz açıkken eski turuncuya (0xFFFFB020) yakın kalır.
  static Color _trackColor(int index) {
    const goldenAngle = 137.508;
    const baseHue = 38.0; // eski sabit turuncunun hue'su
    final hue = (baseHue + index * goldenAngle) % 360;
    return HSLColor.fromAHSL(1, hue, 0.85, 0.56).toColor();
  }

  @override
  Widget build(BuildContext context) {
    if (_polylines.isEmpty) return const SizedBox.shrink();
    return PolylineLayer<String>(
      polylines: _polylines,
      cullingMargin: 40,
      // 2.5 idi: dağ geçidi gibi sık virajlı izlerde köşeleri kesip yolu
      // takip etmeyen kaba bir çizgiye dönüştürüyordu. Küçük bir tolerans
      // hâlâ 30+ iz açıkken çizim maliyetini düşürür ama viraj detayını
      // korur.
      simplificationTolerance: 0.4,
      hitNotifier: widget.hitNotifier,
    );
  }
}

/// İz rozetleri — yalnızca küçük nokta; isim etiketi [_ClampedTrackNameLabel]
/// ile ekran içinde gösterilir (Marker taşması yok).
class _TrackBadgeLayer extends StatefulWidget {
  const _TrackBadgeLayer({
    required this.tracks,
    this.selectedTrackId,
    required this.onTap,
  });

  final List<MapTrack> tracks;
  final String? selectedTrackId;
  final void Function(String id, LatLng anchor) onTap;

  @override
  State<_TrackBadgeLayer> createState() => _TrackBadgeLayerState();
}

class _TrackBadgeLayerState extends State<_TrackBadgeLayer> {
  List<Marker> _markers = const [];

  @override
  void initState() {
    super.initState();
    _rebuildMarkers();
  }

  @override
  void didUpdateWidget(covariant _TrackBadgeLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameTrackRefs(oldWidget.tracks, widget.tracks) ||
        oldWidget.selectedTrackId != widget.selectedTrackId) {
      _rebuildMarkers();
    }
  }

  bool _sameTrackRefs(List<MapTrack> a, List<MapTrack> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  void _rebuildMarkers() {
    const size = 18.0;
    final markers = <Marker>[];
    for (final track in widget.tracks) {
      final center = _trackAnchor(track);
      if (center == null) continue;
      final selected = track.id == widget.selectedTrackId;
      markers.add(
        Marker(
          point: center,
          width: size,
          height: size,
          alignment: Alignment.center,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.onTap(track.id, center),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFFFF8C12)
                    : const Color(0xE8FF8C12),
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? const Color(0xFFFFFFFF) : Colors.white,
                  width: selected ? 2.5 : 1.5,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x44000000),
                    blurRadius: 3,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: const Icon(
                Icons.route,
                color: Colors.white,
                size: 10,
              ),
            ),
          ),
        ),
      );
    }
    _markers = markers;
  }

  LatLng? _trackAnchor(MapTrack track) {
    final b = track.bounds;
    if (b != null &&
        b.south.isFinite &&
        b.north.isFinite &&
        b.west.isFinite &&
        b.east.isFinite) {
      return LatLng((b.south + b.north) / 2, (b.west + b.east) / 2);
    }
    final pts = [
      for (final p in track.points)
        if (isValidGps(p.latitude, p.longitude)) p.latLng,
    ];
    if (pts.isEmpty) return null;
    return pts[pts.length ~/ 2];
  }

  @override
  Widget build(BuildContext context) {
    if (_markers.isEmpty) return const SizedBox.shrink();
    return MarkerLayer(markers: _markers);
  }
}

/// Rota ismi — harita Marker'ı yerine ekran koordinatında; kenarlardan
/// taşmasın diye left/top clamp edilir. Harita pan/zoom olunca güncellenir.
class _ClampedTrackNameLabel extends StatefulWidget {
  const _ClampedTrackNameLabel({
    required this.mapController,
    required this.point,
    required this.name,
    required this.onTap,
  });

  final MapController mapController;
  final LatLng point;
  final String name;
  final VoidCallback onTap;

  @override
  State<_ClampedTrackNameLabel> createState() => _ClampedTrackNameLabelState();
}

class _ClampedTrackNameLabelState extends State<_ClampedTrackNameLabel> {
  StreamSubscription<MapEvent>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.mapController.mapEventStream.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant _ClampedTrackNameLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mapController != widget.mapController) {
      _sub?.cancel();
      _sub = widget.mapController.mapEventStream.listen((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, box) {
          Offset screen;
          try {
            screen =
                widget.mapController.camera.latLngToScreenOffset(widget.point);
          } catch (_) {
            return const SizedBox.shrink();
          }
          if (!screen.dx.isFinite || !screen.dy.isFinite) {
            return const SizedBox.shrink();
          }

          const margin = 8.0;
          const maxW = 220.0;
          const h = 32.0;
          // Noktanın üstünde, yatayda ortalı; taşarsa kenara yasla.
          var left = screen.dx - maxW / 2;
          var top = screen.dy - h - 12;
          final maxLeft = math.max(margin, box.maxWidth - maxW - margin);
          final maxTop = math.max(margin, box.maxHeight - h - margin);
          left = left.clamp(margin, maxLeft);
          top = top.clamp(margin, maxTop);

          return Stack(
            children: [
              Positioned(
                left: left,
                top: top,
                width: maxW,
                child: GestureDetector(
                  onTap: widget.onTap,
                  child: Align(
                    alignment: Alignment.center,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xE8121C28),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xE8FF8C12),
                          width: 1.5,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x44000000),
                            blurRadius: 3,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.route,
                            color: Color(0xFFFF8C12),
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              widget.name,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
