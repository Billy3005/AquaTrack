import 'package:aquatrack_app/core/di/app_providers.dart';
import 'package:aquatrack_app/core/storage/storage_service.dart';
import 'package:aquatrack_app/features/level/providers/level_provider.dart';
import 'package:aquatrack_app/features/onboarding/walkthrough_overlay.dart';
import 'package:aquatrack_app/features/reminders/providers/reminder_provider.dart';
import 'package:aquatrack_app/shared/widgets/bottom_nav.dart';
import 'package:aquatrack_app/shared/widgets/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/home/home_test_helpers.dart';

class _IdleReminders extends ReminderNotifier {
  @override
  ReminderState build() => const ReminderState(loading: false);
}

class _Tab extends StatelessWidget {
  final String name;
  const _Tab(this.name);

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text('Màn $name'),
          TextButton(
            onPressed: () => showAppBottomSheet<void>(
              context: context,
              builder: (sheet) => TextButton(
                onPressed: () => showDialog<void>(
                  context: sheet,
                  builder: (dialog) => TextButton(
                    onPressed: () => Navigator.of(dialog).pop(),
                    child: const Text('Đóng hộp thoại'),
                  ),
                ),
                child: const Text('Mở hộp thoại'),
              ),
            ),
            child: const Text('Mở bảng'),
          ),
        ],
      );
}

Future<void> _pumpTabs(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({WalkthroughHost.seenKey: true});
  final storage = StorageServiceImpl();
  await storage.initialize();

  final router = GoRouter(
    initialLocation: '/',
    routes: [
      ShellRoute(
        builder: (_, __, child) => BottomNavigationWrapper(child: child),
        routes: [
          GoRoute(
            path: '/',
            pageBuilder: (_, state) => tabPage(state, const _Tab('Nước')),
          ),
          GoRoute(
            path: '/profile',
            pageBuilder: (_, state) => tabPage(state, const _Tab('Hồ sơ')),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageServiceProvider.overrideWithValue(storage),
        reminderProvider.overrideWith(_IdleReminders.new),
        levelNotifierProvider
            .overrideWith(() => StubLevelNotifier(buildLevelState())),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a tab opens even while a screen is open on top of another tab', (
    tester,
  ) async {
    await _pumpTabs(tester);
    Navigator.of(tester.element(find.text('Màn Nước'))).push(
      MaterialPageRoute<void>(builder: (_) => const Text('Màn con')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Màn con'), findsOneWidget);

    await tester.tap(find.text('Hồ sơ'));
    await tester.pumpAndSettle();
    expect(find.text('Màn con'), findsNothing);
    expect(find.text('Màn Hồ sơ').hitTestable(), findsOneWidget);
  });

  testWidgets('system Back closes what is open, then goes Home, then leaves', (
    tester,
  ) async {
    // What Android is told: true means Back goes to the app, false means Back
    // leaves it.
    bool? appHandlesBack;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
          appHandlesBack = call.arguments as bool;
        }
        return null;
      },
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pumpTabs(tester);
    expect(appHandlesBack, isNot(isTrue));

    // A dialog over a sheet used to switch Back off when it closed.
    await tester.tap(find.text('Mở bảng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở hộp thoại'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đóng hộp thoại'));
    await tester.pumpAndSettle();
    expect(appHandlesBack, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Mở hộp thoại'), findsNothing);
    expect(find.text('Màn Nước'), findsOneWidget);
    expect(appHandlesBack, isFalse);

    await tester.tap(find.text('Hồ sơ'));
    await tester.pumpAndSettle();
    expect(find.text('Màn Hồ sơ'), findsOneWidget);
    expect(appHandlesBack, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Màn Nước'), findsOneWidget);
    expect(appHandlesBack, isFalse);
  });
}
