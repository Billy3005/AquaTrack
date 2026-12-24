@Tags(<String>['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:aquatrack_app/core/theme/app_colors.dart';
import 'package:aquatrack_app/features/avatars/data/avatar_catalog.dart';
import 'package:aquatrack_app/features/avatars/widgets/aqua_avatar.dart';
import 'package:aquatrack_app/features/avatars/widgets/avatar_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('avatar frames preview', (tester) async {
    tester.view
      ..physicalSize = const Size(1200, 1130)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    const wearers = [
      'giot_nuoc',
      'suong_mai',
      'suoi_non',
      'hai_lam',
      'thuy_linh',
      'hai_vuong',
    ];

    Widget framed(int i, double size) => AvatarFrame(
          frame: AvatarFrameStyle.values[i],
          size: size,
          builder: (bubble) => AvatarBubble(
            spec: kAvatarCatalog.firstWhere((a) => a.id == wearers[i]),
            size: bubble,
          ),
        );

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: AppColors.background,
            child: Column(
              children: [
                Wrap(
                  children: [
                    for (var i = 0; i < 6; i++)
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: framed(i, 360),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                // Double the real size in the friends list (64 dp) and profile.
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [for (var i = 0; i < 6; i++) framed(i, 128)],
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [for (var i = 0; i < 6; i++) framed(i, 56)],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 600)),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final out = File('build/ui-review/avatar_frames.png');
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}
