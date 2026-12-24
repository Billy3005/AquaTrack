import 'dart:async';

import 'package:aquatrack_app/core/services/weather_repository.dart';
import 'package:aquatrack_app/features/home/providers/home_provider.dart';
import 'package:aquatrack_app/features/home/widgets/home_formatters.dart';
import 'package:aquatrack_app/features/home/widgets/home_loading_skeleton.dart';
import 'package:aquatrack_app/features/home/widgets/waterline_hero.dart';
import 'package:aquatrack_app/shared/models/daily_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_helpers.dart';

void main() {
  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  group('Home states', () {
    testWidgets('loading state shows skeleton and never displays 0 ml',
        (tester) async {
      setPhoneViewport(tester);
      final completer = Completer<DailySummary>();

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () => completer.future,
          disableAnimations: true,
        ),
      );
      await tester.pump();

      expect(find.byType(HomeLoadingSkeleton), findsOneWidget);
      expect(find.textContaining('0 ml'), findsNothing);
      expect(find.textContaining('0 /'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'error state shows actionable Vietnamese error and retry, never 0 ml',
        (tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () async => throw Exception('No network'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Không tải được lượng nước hôm nay'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.textContaining('0 / 2.000'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('0% state invites first glass without claiming dehydration',
        (tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () async => buildSummary(currentMl: 0, goalMl: 2000),
          userStats: buildUserStats(goalMl: 2000),
          logsValue: const AsyncValue.data(<TodayLogEntry>[]),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('thiếu nước'), findsNothing);
      expect(find.textContaining('Bắt đầu bằng một ly'), findsOneWidget);
      expect(find.text('Chưa ghi ly nào hôm nay'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('40% state shows formatted ml and remaining sentence',
        (tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () async => buildSummary(currentMl: 800, goalMl: 2000),
          userStats: buildUserStats(goalMl: 2000),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('800'), findsOneWidget);
      expect(find.textContaining('1.200 ml'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('100% state settles calm and shows completion sentence',
        (tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () async =>
              buildSummary(currentMl: 2000, goalMl: 2000),
          userStats: buildUserStats(goalMl: 2000),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2.000'), findsOneWidget);
      expect(find.text('Bạn đã uống đủ mục tiêu hôm nay.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('over 100% state displays surplus ml cleanly without overflow',
        (tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () async =>
              buildSummary(currentMl: 2500, goalMl: 2000),
          userStats: buildUserStats(goalMl: 2000),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2.500'), findsOneWidget);
      expect(find.textContaining('vượt thêm 500 ml'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hot weather state paces sips without claiming extra 300 ml',
        (tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () async =>
              buildSummary(currentMl: 1000, goalMl: 2350),
          weather: const WeatherState(
            condition: WeatherCondition.fresh,
            temperatureCelsius: 36.0,
            locationName: 'TP.HCM',
            confidence: 0.95,
          ),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TP.HCM 36°C'), findsOneWidget);
      expect(find.textContaining('300 ml'), findsNothing);
      expect(find.textContaining('từng ngụm'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'unknown weather is hidden rather than showing fake temperature',
        (tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () async =>
              buildSummary(currentMl: 1000, goalMl: 2000),
          userStats: buildUserStats(goalMl: 2000),
          weather: const WeatherState(
            condition: WeatherCondition.unavailable,
            temperatureCelsius: null,
            locationName: null,
            confidence: 0.0,
          ),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('°C'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('night state shows evening hydration guidance', (tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () async =>
              buildSummary(currentMl: 1400, goalMl: 2000),
          userStats: buildUserStats(goalMl: 2000),
          nowProvider: () => DateTime(2026, 5, 10, 23, 10),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('giấc ngủ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('long level name and long location name do not overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () async =>
              buildSummary(currentMl: 1250, goalMl: 2350),
          userStats: buildUserStats(
            level: 48,
            levelName: 'Chuyên gia hydration cấp độ đặc biệt',
            coins: 999999,
          ),
          weather: const WeatherState(
            condition: WeatherCondition.fresh,
            temperatureCelsius: 31,
            locationName: 'Thành phố Hồ Chí Minh',
            confidence: 0.9,
          ),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('large goal (5.000 ml) formats cleanly without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () async =>
              buildSummary(currentMl: 4200, goalMl: 5000),
          userStats: buildUserStats(goalMl: 5000),
          textScale: 1.3,
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('4.200'), findsOneWidget);
      expect(find.textContaining('800 ml'), findsOneWidget);
      // 800 ml left (> 300 ml) must NOT say "Sắp đủ rồi" even though 84% >= 80%.
      expect(find.textContaining('Sắp đủ rồi'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('heroStatusSentence uses "Sắp đủ rồi" only when <= 300 ml remains',
        () {
      expect(
        HomeFormatters.heroStatusSentence(
          currentMl: 4200,
          goalMl: 5000,
          isNight: false,
        ),
        isNot(contains('Sắp đủ rồi')),
      );
      expect(
        HomeFormatters.heroStatusSentence(
          currentMl: 2049,
          goalMl: 2350,
          isNight: false,
        ),
        isNot(contains('Sắp đủ rồi')),
      );
      expect(
        HomeFormatters.heroStatusSentence(
          currentMl: 2050,
          goalMl: 2350,
          isNight: false,
        ),
        contains('Sắp đủ rồi'),
      );
    });

    test('coach copy avoids unsupported health claims and reminder promises',
        () {
      final morningLow = HomeFormatters.aquaCoachLine(
        rawPercent: 10,
        streak: 5,
        hour: 8,
        isNight: false,
        isHot: false,
      );
      expect(morningLow, isNot(contains('tỉnh táo')));

      final afternoonOnTrack = HomeFormatters.aquaCoachLine(
        rawPercent: 60,
        streak: 12,
        hour: 14,
        isNight: false,
        isHot: false,
      );
      expect(afternoonOnTrack, isNot(contains('đặt nhắc')));
    });

    testWidgets(
        'waterline crest never strikes hero text or tick labels from 0% to 100% in 5% steps',
        (tester) async {
      const size = Size(412, 915);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const goalMl = 2350;
      final geometry = WaterlineHero.computeGeometry(
        viewportWidth: size.width,
        viewportHeight: size.height,
        topInset: 0,
        textScale: 1.0,
        goalMl: goalMl,
      );
      final ticks = geometry.computeTicks(TextDirection.ltr);

      for (int pct = 0; pct <= 100; pct += 5) {
        final currentMl = (goalMl * pct / 100).round();
        final progress = (currentMl / goalMl).clamp(0.0, 1.0);
        final lineY = geometry.yForFraction(progress);
        final amp = geometry.idleWaveAmplitude(progress);
        final lineBandTop = lineY - amp;
        final lineBandBottom = lineY + amp;

        await tester.pumpWidget(
          KeyedSubtree(
            key: ValueKey<int>(pct),
            child: buildHomeHarness(
              summaryLoader: () async =>
                  buildSummary(currentMl: currentMl, goalMl: goalMl),
              userStats: buildUserStats(goalMl: goalMl),
              disableAnimations: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final heroOrigin = tester.getTopLeft(find.byType(WaterlineHero));
        final mlRect = tester
            .getRect(find.text(HomeFormatters.formatMl(currentMl)))
            .shift(-heroOrigin);
        final goalRect = tester
            .getRect(find.text('/ ${HomeFormatters.formatMl(goalMl)} ml'))
            .shift(-heroOrigin);
        final sentence = HomeFormatters.heroStatusSentence(
          currentMl: currentMl,
          goalMl: goalMl,
          isNight: false,
        );
        final sentenceRect =
            tester.getRect(find.text(sentence)).shift(-heroOrigin);

        final heroTextBounds =
            mlRect.expandToInclude(goalRect).expandToInclude(sentenceRect);

        final exclusions = geometry.computeCrestExclusions(
          progress: progress,
          waveAmplitude: amp,
          heroTextRect: heroTextBounds,
          ticks: ticks,
        );

        bool isExcludedHorizontally(Rect textRect) {
          return exclusions.any(
            (span) =>
                span.left <= textRect.left && span.right >= textRect.right,
          );
        }

        // 1. Check every hero text line: if the waterline wave band touches
        //    the text vertically, it MUST be faded out across that text's X.
        for (final textRect in <Rect>[mlRect, goalRect, sentenceRect]) {
          final verticalHit =
              lineBandBottom >= textRect.top && lineBandTop <= textRect.bottom;
          if (verticalHit) {
            expect(
              isExcludedHorizontally(textRect),
              isTrue,
              reason:
                  'At $pct%, waterline band [$lineBandTop..$lineBandBottom] '
                  'struck hero text rect $textRect without being faded out',
            );
          }
        }

        // 2. Check every measuring-cup tick label:
        //    - Every tick label sits strictly ABOVE its own tick + wave crest.
        //    - If the current waterline band hits any tick label vertically,
        //      it MUST be faded out across that tick label's X.
        for (final tick in ticks) {
          expect(
            tick.labelRect.bottom,
            lessThan(tick.tickY - WaterlineGeometry.maxIdleWaveAmp),
            reason:
                'Tick ${tick.label} label must sit strictly above its tick + wave',
          );
          final verticalHit = lineBandBottom >= tick.labelRect.top &&
              lineBandTop <= tick.labelRect.bottom;
          if (verticalHit) {
            expect(
              isExcludedHorizontally(tick.labelRect),
              isTrue,
              reason:
                  'At $pct%, waterline band [$lineBandTop..$lineBandBottom] '
                  'struck tick label ${tick.label} (${tick.labelRect}) without fade',
            );
          }
        }
      }
    });

    testWidgets('coffee or tea as latest drink does not give diuretic advice',
        (tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () async =>
              buildSummary(currentMl: 1200, goalMl: 2000),
          userStats: buildUserStats(goalMl: 2000),
          logsValue: AsyncValue.data([
            TodayLogEntry(
              id: 'srv_coffee',
              liquidType: 'coffee',
              volumeMl: 200,
              loggedAt: DateTime(2026, 5, 10, 13, 45),
            ),
          ]),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('lợi tiểu'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Reduced motion (MediaQuery.disableAnimations = true)', () {
    testWidgets('loaded Home runs no repeating animation', (tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () async =>
              buildSummary(currentMl: 1250, goalMl: 2350),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        SchedulerBinding.instance.transientCallbackCount,
        0,
        reason:
            'No repeating animation should be scheduled under reduced motion',
      );
    });

    testWidgets(
        'loading skeleton runs no repeating animation under reduced motion',
        (tester) async {
      setPhoneViewport(tester);
      final completer = Completer<DailySummary>();

      await tester.pumpWidget(
        buildHomeHarness(
          summaryLoader: () => completer.future,
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        SchedulerBinding.instance.transientCallbackCount,
        0,
        reason: 'Skeleton must remain static when disableAnimations is true',
      );
    });
  });
}
