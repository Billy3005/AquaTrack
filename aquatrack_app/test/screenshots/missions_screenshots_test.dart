@Tags(<String>['screenshots'])
library;

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/missions/missions_screen_redesign.dart';
import 'package:aquatrack_app/features/missions/models/quest.dart';
import 'package:aquatrack_app/features/missions/providers/quests_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/missions/missions_screen_test.dart';
import 'screenshot_helpers.dart';

class _ScreenshotQuestsNotifier extends QuestsNotifier {
  _ScreenshotQuestsNotifier(QuestsState initial) : super(null, initial);

  @override
  Future<void> load() async {}
}

Widget _wrap(QuestsState state, {double textScale = 1.0}) {
  return ProviderScope(
    overrides: [
      questsProvider.overrideWith((ref) => _ScreenshotQuestsNotifier(state)),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        );
      },
      home: MissionsScreenRedesign(
        nowProvider: () => DateTime(2026, 5, 10, 14, 0),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await loadReviewFonts();
  });

  testWidgets('missions loading 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'missions_loading_412x915.png',
      child: _wrap(const QuestsState(isLoading: true)),
    );
  });

  testWidgets('missions error 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'missions_error_412x915.png',
      child: _wrap(
        const QuestsState(
          error: 'Không thể kết nối máy chủ. Kiểm tra mạng và thử lại.',
        ),
      ),
    );
  });

  testWidgets('missions empty 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'missions_empty_412x915.png',
      child: _wrap(
        QuestsState(
          data: buildSampleQuestsData(daily: const [], weekly: const []),
        ),
      ),
    );
  });

  testWidgets('missions daily full 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'missions_daily_full_412x915.png',
      child: _wrap(QuestsState(data: buildSampleQuestsData())),
    );
  });

  testWidgets('missions weekly full 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'missions_weekly_full_412x915.png',
      child: _wrap(QuestsState(data: buildSampleQuestsData())),
      afterPump: (tester) async {
        await tester.tap(find.text('Tuần này (1)'));
        await tester.pump(const Duration(milliseconds: 350));
      },
    );
  });

  testWidgets('missions long and large 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'missions_long_large_412x915.png',
      child: _wrap(
        QuestsState(
          data: buildSampleQuestsData(
            coins: 125400,
            streak: 365,
            daily: const [
              Quest(
                id: 'long_1',
                period: 'daily',
                name:
                    'Duy trì thói quen uống đủ lượng nước tiêu chuẩn mỗi buổi sáng và chiều liên tục',
                description:
                    'Ghi nhận từng ngụm nước nhỏ xuyên suốt ngày làm việc dài',
                unit: 'ml',
                progress: 100000,
                target: 100000,
                rewardXp: 12500,
                rewardCoin: 25000,
                isBonus: false,
                isChest: false,
                done: true,
                claimed: false,
              ),
            ],
          ),
        ),
      ),
    );
  });

  testWidgets('missions 320x568 text scale 1.3', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'missions_320x568_scale13.png',
      size: const Size(320, 568),
      child: _wrap(QuestsState(data: buildSampleQuestsData()), textScale: 1.3),
    );
  });
}
