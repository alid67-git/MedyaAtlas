import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:video_player/video_player.dart';

import '../models/library_media.dart';
import '../services/host_platform.dart';
import '../services/media_mime.dart';
import '../services/photo_orient.dart';
import '../services/web_open.dart';
import 'process_host.dart';
import 'video_file.dart';

IconData kindVideoIcon(MediaKind kind) =>
    kind == MediaKind.drone ? Icons.flight : Icons.videocam;

String _externalReopenLabel() {
  if (hostIsAndroid) return 'Yeniden aç';
  if (hostIsWindows) return 'Windows’ta aç';
  return 'Sistem oynatıcıda aç';
}

/// Sağ panel / ızgara için ilk kare (sessiz, duraklatılmış).
class VideoThumb extends StatefulWidget {
  const VideoThumb({
    super.key,
    required this.path,
    required this.kind,
    this.resolveUrl,
  });

  final String? path;
  final MediaKind kind;
  /// Web: blob bittiyse yeniden seçin (kopya tutulmaz).
  final Future<String?> Function()? resolveUrl;

  @override
  State<VideoThumb> createState() => _VideoThumbState();
}

class _VideoThumbState extends State<VideoThumb> {
  VideoPlayerController? _controller;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(covariant VideoThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.resolveUrl != widget.resolveUrl) {
      _disposeController();
      _loading = true;
      _open();
    }
  }

  Future<void> _open() async {
    // resolveUrl varsa önce onu dene (Android content://; web canlı blob).
    String? primary = widget.path;
    if (widget.resolveUrl != null) {
      if (primary == null ||
          primary.isEmpty ||
          !kIsWeb ||
          !isWebPlayableUrl(primary) ||
          primary.startsWith('blob:')) {
        final resolved = await widget.resolveUrl!();
        if (resolved != null && resolved.isNotEmpty) {
          primary = resolved;
        }
      }
    }
    if (primary == null ||
        primary.isEmpty ||
        (kIsWeb && !isWebPlayableUrl(primary))) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final fallback = widget.path;
    final preferFile =
        hostIsAndroid &&
        (widget.kind == MediaKind.drone || widget.kind == MediaKind.gopro);
    final controller = await openVideoControllerWithFallback(
      primary: primary,
      fallbackPath: fallback,
      preferFileFirst: preferFile,
    );
    if (controller == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      await controller.setVolume(0);
      await controller.pause();
      if (!mounted) {
        await _safeDispose(controller);
        return;
      }
      setState(() {
        _controller = controller;
        _loading = false;
      });
    } catch (_) {
      await _safeDispose(controller);
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _safeDispose(VideoPlayerController c) async {
    try {
      await c.pause();
    } catch (_) {}
    try {
      await c.setVolume(0);
    } catch (_) {}
    try {
      await c.dispose();
    } catch (_) {}
  }

  void _disposeController() {
    final c = _controller;
    _controller = null;
    if (c == null) return;
    unawaited(_safeDispose(c));
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    if (c != null && c.value.isInitialized) {
      final size = c.value.size;
      return Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: Colors.black,
            child: FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: size.width == 0 ? 16 : size.width,
                height: size.height == 0 ? 9 : size.height,
                child: VideoPlayer(c),
              ),
            ),
          ),
          const Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.play_circle_fill, size: 22, color: Colors.white70),
            ),
          ),
        ],
      );
    }
    return ColoredBox(
      color: Colors.black26,
      child: Center(
        child: _loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(kindVideoIcon(widget.kind)),
      ),
    );
  }
}

/// Tam ekran görüntüleyici için oynatılabilir video.
class VideoPlaybackPane extends StatefulWidget {
  const VideoPlaybackPane({
    super.key,
    required this.path,
    required this.name,
    required this.kind,
    this.posterBytes,
    this.preferExternal = false,
    this.active = true,
    this.resolveUrl,
  });

  final String? path;
  final String name;
  final MediaKind kind;
  final Uint8List? posterBytes;
  /// Windows’ta HEVC (GoPro/DJI) için sistem oynatıcı öner.
  final bool preferExternal;
  /// false iken duraklat (PageView komşu sayfa / geri).
  final bool active;
  final Future<String?> Function()? resolveUrl;

  @override
  State<VideoPlaybackPane> createState() => _VideoPlaybackPaneState();
}

class _VideoPlaybackPaneState extends State<VideoPlaybackPane>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  String? _status;
  var _loading = true;
  var _openedExternal = false;
  /// Uygulama içi denenen birincil kaynak (content:// veya blob/path).
  String? _resolvedPath;
  /// Sistem oynatıcı için dosya yolu (content:// değil).
  String? _externalOpenPath;
  /// Web: yeni sekme tutamacı — geri gidince kapat (ses kesilsin).
  Object? _externalTab;

  bool get _windowsExternalFirst =>
      widget.preferExternal && hostIsWindows;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(_pauseInApp());
    }
  }

  @override
  void didUpdateWidget(covariant VideoPlaybackPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.resolveUrl != widget.resolveUrl) {
      _disposeController();
      _closeExternalTab();
      _status = null;
      _loading = true;
      _openedExternal = false;
      _resolvedPath = null;
      _externalOpenPath = null;
      _start();
      return;
    }
    if (oldWidget.active != widget.active) {
      if (widget.active) {
        if (_controller != null) {
          unawaited(_resumeIfReady());
        } else {
          _loading = true;
          _status = null;
          unawaited(_start());
        }
      } else {
        unawaited(_pauseInApp());
      }
    }
  }

  Future<void> _start() async {
    // Komşu PageView sayfası: henüz yükleme / oynatma yok (ses + CPU).
    if (!widget.active) {
      if (mounted) {
        setState(() {
          _loading = false;
          _status = null;
        });
      }
      return;
    }
    // Windows GoPro/DJI: uygulama içi HEVC zayıf — dış oynatıcıyı öner,
    // otomatik açma (geri gidince ses devam etmesin). Kullanıcı düğmeye bassın.
    if (_windowsExternalFirst) {
      await _resolveSources();
      if (mounted) {
        setState(() {
          _loading = false;
          _status =
              'HEVC / GoPro-DJI: uygulama içi oynatma sınırlı. Windows oynatıcıda açın.';
        });
      }
      return;
    }
    await _openInApp();
  }

  /// Android: resolveUrl → MediaStore content:// (file path’ten güvenilir).
  /// Web: canlı blob. Widget.path her zaman yedek / dış oynatıcı.
  Future<void> _resolveSources() async {
    final filePath = widget.path;
    if (filePath != null &&
        filePath.isNotEmpty &&
        !filePath.startsWith('content://') &&
        !(kIsWeb && filePath.startsWith('blob:'))) {
      _externalOpenPath = filePath;
    }

    String? primary = filePath;
    if (widget.resolveUrl != null) {
      // Android telefon medyası: localPath dolu olsa bile content URI dene.
      // Web: blob ölü olabilir — her zaman tazele.
      if (!kIsWeb ||
          primary == null ||
          primary.isEmpty ||
          !isWebPlayableUrl(primary) ||
          primary.startsWith('blob:')) {
        try {
          final resolved = await widget.resolveUrl!();
          if (resolved != null && resolved.isNotEmpty) {
            primary = resolved;
          }
        } catch (_) {}
      }
    }
    _resolvedPath = primary;
    if (_externalOpenPath == null &&
        primary != null &&
        !primary.startsWith('content://')) {
      _externalOpenPath = primary;
    }
  }

  Future<void> _openInApp() async {
    await _resolveSources();
    final path = _resolvedPath;
    if (path == null ||
        path.isEmpty ||
        (kIsWeb && !isWebPlayableUrl(path))) {
      if (mounted) {
        setState(() {
          _loading = false;
          _status = kIsWeb
              ? 'Oynatılamıyor. Medyayı yeniden seçin (web oturumu).'
              : 'Yerel dosya yolu yok.';
        });
      }
      return;
    }

    final preferFile = hostIsAndroid &&
        (widget.kind == MediaKind.drone || widget.kind == MediaKind.gopro);
    final controller = await openVideoControllerWithFallback(
      primary: path,
      fallbackPath: widget.path,
      preferFileFirst: preferFile,
    );
    if (controller == null) {
      // Codec / erişim: otomatik dış oynatıcı YOK — ses sızıntısı yapıyordu.
      if (mounted) {
        setState(() {
          _loading = false;
          _status = kIsWeb
              ? 'Uygulama içi oynatılamadı (HEVC/codec). «Safari’de aç» deneyin.'
              : hostIsAndroid
                  ? 'Uygulama içi oynatılamadı. İsterseniz telefon oynatıcısında açın.'
                  : 'Uygulama içi oynatılamadı. İsterseniz sistem oynatıcıda açın.';
        });
      }
      return;
    }

    try {
      await controller.setLooping(true);
      if (!mounted) {
        await _safeDispose(controller);
        return;
      }
      controller.addListener(() {
        if (mounted) setState(() {});
      });
      setState(() {
        _controller = controller;
        _loading = false;
        _status = null;
      });
      if (widget.active) {
        await controller.play();
      } else {
        await controller.pause();
      }
    } catch (_) {
      await _safeDispose(controller);
      if (mounted) {
        setState(() {
          _loading = false;
          _status = kIsWeb
              ? 'Uygulama içi oynatılamadı. «Safari’de aç» deneyin.'
              : hostIsAndroid
                  ? 'Uygulama içi oynatılamadı. İsterseniz telefon oynatıcısında açın.'
                  : 'Uygulama içi oynatılamadı. İsterseniz sistem oynatıcıda açın.';
        });
      }
    }
  }

  Future<void> _pauseInApp() async {
    final c = _controller;
    if (c == null) return;
    try {
      await c.pause();
    } catch (_) {}
    try {
      await c.setVolume(0);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _resumeIfReady() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    try {
      await c.setVolume(1);
      await c.play();
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _safeDispose(VideoPlayerController c) async {
    try {
      await c.pause();
    } catch (_) {}
    try {
      await c.setVolume(0);
    } catch (_) {}
    try {
      await c.dispose();
    } catch (_) {}
  }

  void _disposeController() {
    final c = _controller;
    _controller = null;
    if (c == null) return;
    unawaited(_safeDispose(c));
  }

  void _closeExternalTab() {
    final tab = _externalTab;
    _externalTab = null;
    if (tab != null) closeOpenedTab(tab);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeController();
    _closeExternalTab();
    super.dispose();
  }

  void _toggle() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.isPlaying) {
      c.pause();
    } else {
      c.setVolume(1);
      c.play();
    }
    setState(() {});
  }

  Future<void> _openExternally() async {
    final candidates = <String>[];
    void add(String? p) {
      if (p == null || p.isEmpty) return;
      if (candidates.contains(p)) return;
      candidates.add(p);
    }

    if (hostIsAndroid && _resolvedPath?.startsWith('content://') == true) {
      add(_resolvedPath);
    }
    add(_externalOpenPath);
    add(_resolvedPath);
    add(widget.path);

    // Önceki dış sekme / oynatma kalıntısını kapat.
    _closeExternalTab();

    for (final path in candidates) {
      try {
        if (kIsWeb && isWebPlayableUrl(path)) {
          _externalTab = openUrlInNewTab(path);
          _openedExternal = true;
          if (mounted) {
            setState(() {
              _status =
                  'Safari’de açıldı. Geri dönünce sekme kapanır; ses devam ederse sekmeyi kapatın.';
            });
          }
          return;
        }
        if (isWebPlayableUrl(path)) continue;
        if (hostIsWindows) {
          await openPathWithWindowsShell(path);
        } else {
          await OpenFilex.open(path);
        }
        _openedExternal = true;
        if (mounted) {
          setState(() {
            _status = hostIsAndroid
                ? 'Telefon oynatıcısında açıldı. Geri dönünce ses devam ederse oynatıcıyı kapatın.'
                : 'Sistem oynatıcısında açıldı. Geri dönünce ses devam ederse oynatıcıyı kapatın.';
          });
        }
        return;
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _status = 'Dış oynatıcı açılamadı.';
        _openedExternal = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final poster = widget.posterBytes;
    if (_loading && poster == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final c = _controller;
    if (c != null && c.value.isInitialized) {
      final size = c.value.size;
      return Column(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _toggle,
              child: Center(
                child: AspectRatio(
                  aspectRatio: c.value.aspectRatio == 0
                      ? (size.width > 0 && size.height > 0
                          ? size.width / size.height
                          : 16 / 9)
                      : c.value.aspectRatio,
                  child: Stack(
                    alignment: Alignment.center,
                    fit: StackFit.expand,
                    children: [
                      if (poster != null)
                        OrientedMemoryImage(poster, fit: BoxFit.contain),
                      VideoPlayer(c),
                      if (!c.value.isPlaying)
                        const Icon(
                          Icons.play_circle_fill,
                          size: 64,
                          color: Colors.white70,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          VideoProgressIndicator(
            c,
            allowScrubbing: true,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: c.value.isPlaying ? 'Duraklat' : 'Oynat',
                  onPressed: _toggle,
                  icon: Icon(
                    c.value.isPlaying ? Icons.pause : Icons.play_arrow,
                  ),
                ),
                Expanded(
                  child: Text(
                    widget.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
                if (!kIsWeb)
                  IconButton(
                    tooltip: _externalReopenLabel(),
                    onPressed: _openExternally,
                    icon: const Icon(Icons.open_in_new),
                  )
                else
                  IconButton(
                    tooltip: 'Safari’de aç',
                    onPressed: _openExternally,
                    icon: const Icon(Icons.open_in_new),
                  ),
              ],
            ),
          ),
        ],
      );
    }

    // Pasif komşu sayfa — henüz yüklenmedi; sadece poster / ikon.
    if (!widget.active && _controller == null && _status == null) {
      if (poster != null) {
        return OrientedMemoryImage(poster, fit: BoxFit.contain);
      }
      return Center(
        child: Icon(kindVideoIcon(widget.kind), size: 48, color: Colors.white54),
      );
    }

    // Uygulama içi oynatılamadı — dış oynatıcıyı kullanıcı açar (otomatik değil).
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (poster != null) ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: OrientedMemoryImage(poster, fit: BoxFit.contain),
              ),
              const SizedBox(height: 16),
            ] else if (_loading)
              const CircularProgressIndicator()
            else
              Icon(kindVideoIcon(widget.kind), size: 56, color: Colors.white70),
            Text(
              widget.name,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
            if (_status != null) ...[
              const SizedBox(height: 8),
              Text(
                _status!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54),
              ),
            ],
            if (widget.active) ...[
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                onPressed: _openExternally,
                icon: const Icon(Icons.open_in_new),
                label: Text(kIsWeb ? 'Safari’de aç' : _externalReopenLabel()),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
