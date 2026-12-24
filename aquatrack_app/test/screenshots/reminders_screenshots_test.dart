@Tags(<String>['screenshots'])
library;

import 'package:aquatrack_app/core/theme/app_colors.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/reminders/data/reminder_slot.dart';
import 'package:aquatrack_app/features/reminders/providers/reminder_provider.dart';
import 'package:aquatrack_app/features/reminders/widgets/reminder_sheets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'screenshot_helpers.dart';

class _ScreenshotReminderNotifier extends ReminderNotifier {
  final ReminderState initial;
  _ScreenshotReminderNotifier(this.initial);

  @override
  ReminderState build() => initial;
}

Widget _wrap({
  required Widget sheet,
  required bool permissionGranted,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      reminderProvider.overrideWith(
        () => _ScreenshotReminderNotifier(
          ReminderState(
            slots: const [
              ReminderSlot(
                id: 's1',
                hour: 8,
                minute: 30,
                tone: ReminderTone.friendly,
                enabled: true,
              ),
              ReminderSlot(
                id: 's2',
                hour: 14,
                minute: 0,
                tone: ReminderTone.gentle,
                enabled: true,
              ),
            ],
            permissionGranted: permissionGranted,
            loading: false,
          ),
        ),
      ),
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
      home: Scaffold(
        backgroundColor: AppColors.background,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: sheet,
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await loadReviewFonts();
  });

  const existingSlot = ReminderSlot(
    id: 's1',
    hour: 8,
    minute: 30,
    tone: ReminderTone.friendly,
    enabled: true,
  );

  testWidgets('reminders edit sheet permission on 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'reminders_edit_sheet_412x915.png',
      child: _wrap(
        sheet: const SlotEditSheet(existing: existingSlot),
        permissionGranted: true,
      ),
    );
  });

  testWidgets('reminders edit sheet permission off 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'reminders_permission_off_412x915.png',
      child: _wrap(
        sheet: const SlotEditSheet(existing: existingSlot),
        permissionGranted: false,
      ),
    );
  });

  testWidgets('reminders suggestion sheet 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'reminders_suggestion_412x915.png',
      child: _wrap(
        sheet: const SuggestionSheet(),
        permissionGranted: true,
      ),
    );
  });

  testWidgets('reminders 320x568 text scale 1.3', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'reminders_320x568_scale13.png',
      size: const Size(320, 568),
      child: _wrap(
        sheet: const SlotEditSheet(existing: existingSlot),
        permissionGranted: false,
        textScale: 1.3,
      ),
    );
  });
}
