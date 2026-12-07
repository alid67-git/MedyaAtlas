import 'package:flutter_test/flutter_test.dart';
import 'package:medyaatlas/services/media_mime.dart';

void main() {
  group('effectiveMediaMime', () {
    test('uses extension when declared MIME empty (Files/HDD)', () {
      expect(
        effectiveMediaMime(name: 'clip.mp4', declaredMime: ''),
        'video/mp4',
      );
      expect(
        effectiveMediaMime(name: 'clip.MP4', declaredMime: null),
        'video/mp4',
      );
      expect(
        effectiveMediaMime(name: 'IMG_0282.mov', declaredMime: ''),
        'video/quicktime',
      );
    });

    test('ignores generic octet-stream', () {
      expect(
        effectiveMediaMime(
          name: 'drone.mp4',
          declaredMime: 'application/octet-stream',
        ),
        'video/mp4',
      );
    });

    test('keeps real declared video MIME', () {
      expect(
        effectiveMediaMime(name: 'x.bin', declaredMime: 'video/mp4'),
        'video/mp4',
      );
    });
  });
}
