import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'package:file_picker/file_picker.dart';

import 'folder_types.dart';
import 'file_picker_safe.dart';
import 'host_platform.dart';
import 'ios_scoped_folder.dart';
import 'media_kind.dart';
import 'scan_paths.dart';
import 'volume_mount.dart';

export 'folder_types.dart';

/// SD / büyük klasör: tek [stat], ilerleme, UI’ye nefes aldırma, iptal.
Future<FolderPickResult> scanMediaDirectory(
  String dirPath, {
  String? folderName,
  void Function(int found, String currentPath)? onProgress,
  bool Function()? isCancelled,
}) async {
  final items = <FolderMediaRef>[];
  final normalized = normalizeRootPath(dirPath);
  final queue = Queue<Directory>()..add(Directory(dirPath));
  var found = 0;
  var seen = 0;

  while (queue.isNotEmpty) {
    if (isCancelled?.call() == true) break;
    final dir = queue.removeFirst();
    if (shouldSkipScanDirectory(dir.path)) {
      continue;
    }

    // recursive:true kullanma — Android/data PathAccessException tüm stream’i kırar.
    final List<FileSystemEntity> children;
    try {
      children = await dir.list(followLinks: false).toList();
    } on PathAccessException {
      continue;
    } on FileSystemException {
      continue;
    } catch (_) {
      continue;
    }

    final subdirs = <Directory>[];
    for (final entity in children) {
      seen++;
      if (seen % 10 == 0) {
        if (isCancelled?.call() == true) break;
        await Future<void>.delayed(Duration.zero);
      }
      try {
        if (entity is Directory) {
          if (!shouldSkipScanDirectory(entity.path)) {
            subdirs.add(entity);
          }
          continue;
        }
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (!isMediaName(name)) continue;

        final st = await entity.stat();
        final size = st.size;
        final captured = entity;
        final relative =
            p.relative(entity.path, from: dirPath).replaceAll(r'\', '/');
        items.add(
          FolderMediaRef(
            name: name,
            size: size,
            relativePath: relative,
            localPath: captured.path,
            lastModified: st.modified,
            readHead: (maxBytes) => _readHead(captured, size, maxBytes),
          ),
        );
        found++;
        if (found % 15 == 0 || found == 1) {
          onProgress?.call(found, entity.path);
          await Future<void>.delayed(Duration.zero);
        }
      } on PathAccessException {
        // Tek dosya/klasör — devam.
      } on FileSystemException {
        // Tek dosya/klasör — devam.
      } catch (_) {}
    }

    if (isCancelled?.call() == true) break;

    // Önce DCIM / GoPro / DJI — 5TB kökte medya erken bulunur.
    subdirs.sort(
      (a, b) => mediaScanPriority(a.path).compareTo(mediaScanPriority(b.path)),
    );
    for (final d in subdirs) {
      queue.add(d);
    }
  }

  onProgress?.call(found, dirPath);

  if (items.length <= 5000) {
    items.sort((a, b) {
      final left = (a.relativePath ?? a.name).toLowerCase();
      final right = (b.relativePath ?? b.name).toLowerCase();
      return left.compareTo(right);
    });
  }

  return FolderPickResult(
    folderName: folderName ?? displayNameForRoot(dirPath),
    rootPath: normalized,
    items: items,
  );
}

Future<FolderPickResult?> pickMediaFolder({
  void Function(int found, String currentPath)? onProgress,
  bool Function()? isCancelled,
}) async {
  final String? dirPath;
  if (hostIsIOS) {
    // Security-scoped erişim — harici HDD / Dosyalar klasörü için zorunlu.
    dirPath = await IosScopedFolder.pickFolder();
  } else {
    dirPath = await pickDirectoryPathResilient(
      dialogTitle: 'Medya klasörü seç (foto + video)',
    );
  }
  if (dirPath == null) return null;
  try {
    return await scanMediaDirectory(
      dirPath,
      onProgress: onProgress,
      isCancelled: isCancelled,
    );
  } catch (e) {
    if (hostIsIOS) {
      await IosScopedFolder.release(dirPath);
    }
    rethrow;
  }
}

/// SD kart / harici HDD / USB sürücü kökünü seçip tamamını tara.
Future<FolderPickResult?> pickExternalVolume({
  void Function(int found, String currentPath)? onProgress,
  bool Function()? isCancelled,
}) async {
  if (hostIsIOS) {
    final dirPath = await IosScopedFolder.pickFolder();
    if (dirPath == null) return null;
    try {
      final name = displayNameForRoot(dirPath);
      return await scanMediaDirectory(
        dirPath,
        folderName: 'Disk · $name',
        onProgress: onProgress,
        isCancelled: isCancelled,
      );
    } catch (_) {
      await IosScopedFolder.release(dirPath);
      rethrow;
    }
  }
  final dirPath = await pickDirectoryPathResilient(
    dialogTitle: 'SD kart veya harici disk kökünü seç (DCIM / tüm kart)',
  );
  if (dirPath == null) return null;
  final name = displayNameForRoot(dirPath);
  return scanMediaDirectory(
    dirPath,
    folderName: 'Disk · $name',
    onProgress: onProgress,
    isCancelled: isCancelled,
  );
}

/// iOS Dosyalar / harici disk: çoklu dosya (sistem geçici kopya) — klasör taramasına yedek.
Future<FolderPickResult?> pickMultipleMediaFiles() async {
  final result = await pickFilesResilient(
    type: FileType.custom,
    allowMultiple: true,
    allowedExtensions: allMediaExtensions,
    withData: false,
  );
  if (result == null || result.files.isEmpty) return null;

  final items = <FolderMediaRef>[];
  for (final f in result.files) {
    final name = f.name;
    if (!isMediaName(name)) continue;
    final path = f.path;
    if (path == null || path.isEmpty) continue;
    final file = File(path);
    final size = f.size > 0 ? f.size : await file.length();
    DateTime modified;
    try {
      modified = await file.lastModified();
    } catch (_) {
      modified = DateTime.now();
    }
    items.add(
      FolderMediaRef(
        name: name,
        size: size,
        relativePath: name,
        localPath: path,
        lastModified: modified,
        readHead: (maxBytes) => _readHead(file, size, maxBytes),
      ),
    );
  }
  if (items.isEmpty) return null;
  return FolderPickResult(
    folderName: 'Seçilen dosyalar',
    items: items,
  );
}

Future<Uint8List> _readHead(File file, int size, int maxBytes) async {
  final n = math.min(size, maxBytes);
  if (n <= 0) return Uint8List(0);
  final raf = await file.open();
  try {
    return await raf.read(n);
  } finally {
    await raf.close();
  }
}
