import 'dart:io';

import 'package:aquatrack_app/features/reminders/data/hydration_schedule_store.dart';
import 'package:aquatrack_app/features/reminders/data/reminder_slot.dart';
import 'package:aquatrack_app/features/reminders/providers/reminder_provider.dart';
import 'package:aquatrack_app/features/reminders/services/local_notification_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStore implements HydrationScheduleStore {
  @override
  Future<List<ReminderSlot>> loadSchedule() async => defaultSchedule();

  @override
  List<ReminderSlot> defaultSchedule() => [
        const ReminderSlot(
          id: 'a',
          hour: 7,
          minute: 0,
          tone: ReminderTone.friendly,
        ),
      ];

  @override
  Future<int> loadWakeMinutes() async => 7 * 60;

  @override
  Future<int> loadSleepMinutes() async => 22 * 60;

  @override
  Future<void> saveSchedule(List<ReminderSlot> slots) async {}

  @override
  Future<void> saveWindow(int wakeMinutes, int sleepMinutes) async {}
}

class _FakePhone implements LocalNotificationService {
  bool refuses;
  int scheduled = 0;

  _FakePhone({required this.refuses});

  @override
  Future<void> syncSchedule(List<ReminderSlot> slots) async {
    if (refuses) throw PlatformException(code: 'invalid_sound');
    scheduled = slots.length;
  }

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> cancelAll() async {}

  @override
  Future<void> init() async {}
}

void main() {
  test('a schedule the phone refused is not shown as working', () async {
    final phone = _FakePhone(refuses: true);
    final container = ProviderContainer(
      overrides: [
        hydrationScheduleStoreProvider.overrideWithValue(_MemoryStore()),
        localNotificationServiceProvider.overrideWithValue(phone),
      ],
    );
    addTearDown(container.dispose);

    container.read(reminderProvider);
    await pumpEventQueue();
    expect(container.read(reminderProvider).scheduleFailed, isTrue);

    phone.refuses = false;
    await container.read(reminderProvider.notifier).retrySchedule();
    expect(container.read(reminderProvider).scheduleFailed, isFalse);
    expect(phone.scheduled, 1);
  });

  // The release build strips resources it cannot see being used. That silently
  // broke every reminder in 1.0.2, while debug builds worked.
  test('Android resources named only from Dart survive the release build', () {
    const res = 'android/app/src/main/res';
    final service = File(
      'lib/features/reminders/services/local_notification_service.dart',
    ).readAsStringSync();
    final sound = RegExp(
      r"RawResourceAndroidNotificationSound\('(\w+)'\)",
    ).firstMatch(service)!.group(1);
    final icon = RegExp(
      r"AndroidInitializationSettings\('(\w+)'\)",
    ).firstMatch(service)!.group(1);

    expect(File('$res/raw/$sound.wav').existsSync(), isTrue);
    expect(File('$res/drawable/$icon.xml').existsSync(), isTrue);
    final keep = File('$res/raw/keep.xml').readAsStringSync();
    expect(keep, contains('@raw/$sound'));
    expect(keep, contains('@drawable/$icon'));
  });
}
