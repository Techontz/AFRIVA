import 'dart:typed_data';

import 'package:afriva_app/features/portal/content/image_pick.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  testWidgets('shrinkImage downsizes a large cover to a small JPEG', (tester) async {
    final big = img.Image(width: 2400, height: 4266);
    img.fill(big, color: img.ColorRgb8(180, 40, 40));
    final png = Uint8List.fromList(img.encodePng(big));
    final out = await tester.runAsync(() => shrinkImage(png));
    expect(out, isNotNull);
    final decoded = img.decodeJpg(out!)!;
    expect(decoded.height, 1280);
    expect(decoded.width, 720);
  });
}
