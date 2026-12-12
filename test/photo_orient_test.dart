import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medyaatlas/services/photo_orient.dart';

void main() {
  testWidgets('applyExifOrientation rotates 180 for orientation 3', (tester) async {
    final child = applyExifOrientation(const SizedBox(key: Key('photo')), 3);
    expect(child, isA<RotatedBox>());
    expect((child as RotatedBox).quarterTurns, 2);
  });

  testWidgets('applyExifOrientation rotates 90 cw for orientation 6', (tester) async {
    final child = applyExifOrientation(const SizedBox(key: Key('photo')), 6);
    expect(child, isA<RotatedBox>());
    expect((child as RotatedBox).quarterTurns, 1);
  });

  testWidgets('applyExifOrientation leaves orientation 1 unchanged', (tester) async {
    const original = SizedBox(key: Key('photo'));
    final child = applyExifOrientation(original, 1);
    expect(identical(child, original), isTrue);
  });
}
