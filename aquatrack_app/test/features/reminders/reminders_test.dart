import 'dart:async';

import 'package:aquatrack_app/core/theme/app_colors.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/reminders/data/hydration_schedule_store.dart';
import 'package:aquatrack_app/features/reminders/data/reminder_slot.dart';
import 'package:aquatrack_app/features/reminders/providers/reminder_provider.dart';
import 'package:aquatrack_app/features/reminders/services/local_notification_service.dart';
import 'package:aquatrack_app/features/reminders/widgets/reminder_sheets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/responsive_layout_helper.dart';

/// In-memory store exercising real [ReminderSlot.toJson] / [ReminderSlot.fromJson]
/// without touching Hive or the filesystem.
class _InMemoryScheduleStore implements HydrationScheduleStore {
  List<Map<String, dynamic>>? _serializedSlots;
  int _wake = HydrationScheduleStore.defaultWakeMinutes;
  int _sleep = HydrationScheduleStore.defaultSleepMinutes;
  int saveScheduleCalls = 0;
  Completer<void>? pendingSave;

  _InMemoryScheduleStore({List<Map<String, dynamic>>? initialJson})
      : _serializedSlots = initialJson;

  @override
  Future<List<ReminderSlot>> loadSchedule() async {
    if (_serializedSlots == null) return defaultSchedule();
    return _serializedSlots!
        .map((m) => ReminderSlot.fromJson(Map<String, dynamic>.from(m)))
        .toList()
      ..sort((a, b) => a.minutesOfDay.compareTo(b.minutesOfDay));
  }

  @override
  Future<void> saveSchedule(List<ReminderSlot> slots) async {
    saveScheduleCalls++;
    if (pendingSave != null) {
      await pendingSave!.future;
    }
    _serializedSlots = slots.map((s) => s.toJson()).toList();
  }

  @override
  Future<int> loadWakeMinutes() async => _wake;

  @override
  Future<int> loadSleepMinutes() async => _sleep;

  @override
  Future<void> saveWindow(int wakeMinutes, int sleepMinutes) async {
    _wake = wakeMinutes;
    _sleep = sleepMinutes;
  }

  @override
  List<ReminderSlot> defaultSchedule() =>
      HydrationScheduleStore.buildSuggestedSlots(
        wakeMinutes: _wake,
        sleepMinutes: _sleep,
      );
}

class _FakeNotificationService implements LocalNotificationService {
  bool granted;
  int syncCalls = 0;
  int cancelCalls = 0;
  int requestPermissionCalls = 0;
  List<ReminderSlot> lastSyncedSlots = const [];

  _FakeNotificationService({this.granted = true});

  @override
  Future<void> init() async {}

  @override
  Future<bool> hasPermission() async => granted;

  @override
  Future<bool> requestPermission() async {
    requestPermissionCalls++;
    granted = true;
    return true;
  }

  @override
  Future<void> syncSchedule(List<ReminderSlot> slots) async {
    syncCalls++;
    lastSyncedSlots = List<ReminderSlot>.from(slots);
  }

  @override
  Future<void> cancelAll() async {
    cancelCalls++;
  }
}

/// Real stored JSON shape for persisted reminder slots.
List<Map<String, dynamic>> buildRealStoredSlotsJson() {
  return [
    {
      'id': 'slot_morning',
      'hour': 8,
      'minute': 30,
      'tone': 'friendly',
      'enabled': true,
    },
    {
      'id': 'slot_afternoon',
      'hour': 14,
      'minute': 0,
      'tone': 'gentle',
      'enabled': true,
    },
  ];
}

Widget _wrapSheet({
  required Widget sheet,
  required List<Override> overrides,
  double textScale = 1.0,
  bool disableAnimations = true,
}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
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
  testWidgets(
      'feeds real slot JSON through ReminderSlot.fromJson + ReminderNotifier and shows permission-off banner first with fix button',
      (tester) async {
    final store = _InMemoryScheduleStore(
      initialJson: buildRealStoredSlotsJson(),
    );
    final notif = _FakeNotificationService(granted: false);

    await tester.pumpWidget(
      _wrapSheet(
        sheet: const SlotEditSheet(),
        overrides: [
          hydrationScheduleStoreProvider.overrideWithValue(store),
          localNotificationServiceProvider.overrideWithValue(notif),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // Permission-off banner appears with one action button
    expect(find.textContaining('Quyền thông báo đang tắt'), findsOneWidget);
    expect(find.text('Bật thông báo'), findsOneWidget);

    // Tapping fix button requests permission and hides the banner
    await tester.tap(find.text('Bật thông báo'));
    await tester.pumpAndSettle();

    expect(notif.requestPermissionCalls, 1);
    expect(notif.syncCalls, 1);
    expect(notif.lastSyncedSlots.length, 2);
    expect(find.text('Bật thông báo'), findsNothing);
  });

  testWidgets(
      'saving a time/tone change saves and schedules exactly once even on double tap',
      (tester) async {
    final store = _InMemoryScheduleStore(
      initialJson: buildRealStoredSlotsJson(),
    );
    final notif = _FakeNotificationService(granted: true);

    final existing = ReminderSlot.fromJson(buildRealStoredSlotsJson().first);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          hydrationScheduleStoreProvider.overrideWithValue(store),
          localNotificationServiceProvider.overrideWithValue(notif),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: Consumer(
                builder: (context, ref, _) => Center(
                  child: ElevatedButton(
                    onPressed: () =>
                        showSlotEditSheet(context, ref, existing: existing),
                    child: const Text('Mở'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();

    // Reset counts after initial provider load sync so we measure only the edit.
    store.saveScheduleCalls = 0;
    notif.syncCalls = 0;

    // Change tone so edit is real
    await tester.tap(find.text('Năng động'));
    await tester.pump();

    // Hold save in flight to simulate rapid double tap
    final saveGate = Completer<void>();
    store.pendingSave = saveGate;

    await tester.tap(find.text('Lưu thay đổi'));
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pump();

    saveGate.complete();
    await tester.pumpAndSettle();

    // Saved and scheduled EXACTLY ONCE
    expect(store.saveScheduleCalls, 1);
    expect(notif.syncCalls, 1);
    expect(notif.lastSyncedSlots.first.tone, ReminderTone.energetic);
  });

  testWidgets('SuggestionSheet renders preview times and permission-off banner',
      (tester) async {
    final store = _InMemoryScheduleStore(
      initialJson: buildRealStoredSlotsJson(),
    );
    final notif = _FakeNotificationService(granted: false);

    await tester.pumpWidget(
      _wrapSheet(
        sheet: const SuggestionSheet(),
        overrides: [
          hydrationScheduleStoreProvider.overrideWithValue(store),
          localNotificationServiceProvider.overrideWithValue(notif),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Gợi ý lịch nhắc'), findsOneWidget);
    expect(find.text('Bật thông báo'), findsOneWidget);
    expect(find.text('Thức dậy'), findsOneWidget);
    expect(find.text('Đi ngủ'), findsOneWidget);
    expect(find.text('Áp dụng lịch nhắc'), findsOneWidget);
  });

  testWidgets(
      'SlotEditSheet passes 4x3 responsive layout matrix with zero overflow',
      (tester) async {
    final store = _InMemoryScheduleStore(
      initialJson: buildRealStoredSlotsJson(),
    );
    final notif = _FakeNotificationService(granted: false);
    final existing = ReminderSlot.fromJson(buildRealStoredSlotsJson().first);

    await expectResponsiveMatrix(
      tester,
      builder: (scale) => _wrapSheet(
        textScale: scale,
        sheet: SlotEditSheet(existing: existing),
        overrides: [
          hydrationScheduleStoreProvider.overrideWithValue(store),
          localNotificationServiceProvider.overrideWithValue(notif),
        ],
      ),
    );
  });

  testWidgets(
      'SuggestionSheet passes 4x3 responsive layout matrix with zero overflow',
      (tester) async {
    final store = _InMemoryScheduleStore(
      initialJson: buildRealStoredSlotsJson(),
    );
    final notif = _FakeNotificationService(granted: false);

    await expectResponsiveMatrix(
      tester,
      builder: (scale) => _wrapSheet(
        textScale: scale,
        sheet: const SuggestionSheet(),
        overrides: [
          hydrationScheduleStoreProvider.overrideWithValue(store),
          localNotificationServiceProvider.overrideWithValue(notif),
        ],
      ),
    );
  });

  testWidgets('reduced motion leaves zero repeating animations running',
      (tester) async {
    final store = _InMemoryScheduleStore(
      initialJson: buildRealStoredSlotsJson(),
    );
    final notif = _FakeNotificationService(granted: true);

    await tester.pumpWidget(
      _wrapSheet(
        disableAnimations: true,
        sheet: const SlotEditSheet(),
        overrides: [
          hydrationScheduleStoreProvider.overrideWithValue(store),
          localNotificationServiceProvider.overrideWithValue(notif),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
  });
}
