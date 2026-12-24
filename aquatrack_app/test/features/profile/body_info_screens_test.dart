import 'package:aquatrack_app/features/onboarding/body_info_screen.dart';
import 'package:aquatrack_app/features/profile/body_info/body_info.dart';
import 'package:aquatrack_app/features/profile/edit_body_info_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../auth/auth_screens_test.dart' show tapText;
import 'body_info_test_helpers.dart';

const sizes = [
  Size(320, 568),
  Size(360, 800),
  Size(412, 915),
  Size(800, 1280),
];

Future<void> tapAndSettle(WidgetTester tester, String text) async {
  await tapText(tester, text);
  await tester.pumpAndSettle();
}

Future<void> tapTooltip(WidgetTester tester, String tooltip) async {
  await tester.ensureVisible(find.byTooltip(tooltip));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip(tooltip));
  await tester.pumpAndSettle();
}

Future<void> toReview(WidgetTester tester) async {
  await tapAndSettle(tester, 'Nữ');
  for (var i = 0; i < 3; i++) {
    await tapAndSettle(tester, 'Tiếp tục');
  }
}

void main() {
  group('BodyInfo', () {
    test('explained rows add up to the goal everywhere', () {
      for (final gender in [null, 'male', 'female', 'other']) {
        for (final weight in [30.0, 47.5, 60.0, 99.5, 150.0]) {
          for (final age in [10, 16, 25, 70, 100]) {
            for (final activity in activityOptions) {
              for (final health in [
                <String>{},
                {'pregnant'},
                {'kidney', 'lactating'},
              ]) {
                final goal = BodyInfo(
                  gender: gender,
                  weight: weight,
                  age: age,
                  activity: activity.id,
                  health: health,
                ).goal;
                final sum =
                    explainGoal(goal).fold<int>(0, (s, row) => s + row.$2);
                expect(sum, goal.totalMl);
              }
            }
          }
        }
      }
    });

    test('choosing male drops pregnancy and breastfeeding', () {
      final info = const BodyInfo(gender: 'female')
          .toggleHealth('pregnant')
          .toggleHealth('gout')
          .copyWith(gender: 'male');
      expect(info.health, {'gout'});
      expect(
        info.visibleHealthOptions.map((o) => o.id),
        isNot(contains('pregnant')),
      );
    });

    test('out-of-range saved values are clamped, not crashed on', () {
      final info = BodyInfo.fromProfile(
        savedProfile.copyWith(age: 5, height: 250, weight: 200),
      );
      expect((info.age, info.height, info.weight), (10, 210, 150.0));
    });
  });

  testWidgets('every onboarding step fits every size and text scale',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final size in sizes) {
      for (final scale in [1.0, 1.3, 2.0]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          KeyedSubtree(
            key: UniqueKey(),
            child: bodyInfoApp(
              const BodyInfoScreen(),
              FakeProfileNotifier(placeholderProfile),
              scale: scale,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'step 1 $size x$scale');
        await tapAndSettle(tester, 'Nữ');
        await tapAndSettle(tester, 'Tiếp tục');
        expect(tester.takeException(), isNull, reason: 'step 2 $size x$scale');
        await tapAndSettle(tester, 'Tiếp tục');
        await tapAndSettle(tester, 'Bệnh thận');
        expect(tester.takeException(), isNull, reason: 'step 3 $size x$scale');
        await tapAndSettle(tester, 'Tiếp tục');
        expect(find.text('Dùng mục tiêu này'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'step 4 $size x$scale');
      }
    }
  });

  testWidgets('onboarding asks for gender instead of guessing it',
      (tester) async {
    final notifier = FakeProfileNotifier(placeholderProfile);
    await tester.pumpWidget(bodyInfoApp(const BodyInfoScreen(), notifier));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, 'Tiếp tục');
    expect(find.text('Bước 1 trên 4'), findsOneWidget);
    expect(find.text('Chọn một mục để tính được mức nền.'), findsOneWidget);
  });

  testWidgets('system back goes one step back and keeps the answers',
      (tester) async {
    await tester.pumpWidget(
      bodyInfoApp(
        const BodyInfoScreen(),
        FakeProfileNotifier(placeholderProfile),
      ),
    );
    await tester.pumpAndSettle();
    await toReview(tester);
    expect(find.text('Bước 4 trên 4'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Bước 3 trên 4'), findsOneWidget);
    await tapTooltip(tester, 'Quay lại');
    await tapTooltip(tester, 'Quay lại');
    await tapAndSettle(tester, 'Tiếp tục');
    expect(find.text('Bước 2 trên 4'), findsOneWidget);
  });

  testWidgets('onboarding saves once, survives a failure, then opens home',
      (tester) async {
    final notifier = FakeProfileNotifier(placeholderProfile)..fail = true;
    await tester.pumpWidget(bodyInfoApp(const BodyInfoScreen(), notifier));
    await tester.pumpAndSettle();
    await tapTooltip(tester, 'Tăng cân nặng');
    await toReview(tester);

    final button = find.text('Dùng mục tiêu này');
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(notifier.saves, hasLength(1));
    expect(
      find.text('Chưa lưu được. Kiểm tra mạng rồi thử lại.'),
      findsOneWidget,
    );
    expect(find.text('Để sau, vào app trước'), findsOneWidget);

    notifier.fail = false;
    await tapAndSettle(tester, 'Thử lại');
    expect(find.text('TRANG CHU'), findsOneWidget);
    expect(notifier.saves.last, {
      'gender': 'female',
      'age': 25,
      'height': 165,
      'weight': 60.5,
      'activity': const BodyInfo().activity,
      'job': 'office',
      'health': ['none'],
    });
  });

  testWidgets('edit fits every size and text scale', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final size in sizes) {
      for (final scale in [1.0, 1.3, 2.0]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          KeyedSubtree(
            key: UniqueKey(),
            child: bodyInfoApp(
              const EditBodyInfoScreen(),
              FakeProfileNotifier(savedProfile),
              scale: scale,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tapAndSettle(tester, 'Bệnh tim mạch');
        expect(tester.takeException(), isNull, reason: '$size x$scale');
      }
    }
  });

  testWidgets('edit sends only the field that changed', (tester) async {
    final notifier = FakeProfileNotifier(savedProfile);
    await tester.pumpWidget(bodyInfoApp(const EditBodyInfoScreen(), notifier));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, 'Lưu thay đổi');
    expect(notifier.saves, isEmpty, reason: 'nothing changed yet');

    await tapTooltip(tester, 'Tăng cân nặng');
    expect(find.textContaining('Mục tiêu'), findsOneWidget);
    await tapAndSettle(tester, 'Lưu thay đổi');
    expect(notifier.saves, [
      {'weight': 55.5},
    ]);
    expect(find.text('TRANG CHU'), findsOneWidget);
  });

  testWidgets('a habits edit leaves the body fields, and so the goal, alone',
      (tester) async {
    final notifier = FakeProfileNotifier(savedProfile);
    await tester.pumpWidget(bodyInfoApp(const EditBodyInfoScreen(), notifier));
    await tester.pumpAndSettle();
    await tapTooltip(tester, 'Tăng cà phê');
    expect(find.textContaining('Mục tiêu sẽ'), findsNothing);
    await tapAndSettle(tester, 'Lưu thay đổi');
    expect(notifier.saves, [
      {'veggie': 'high', 'coffee': 3, 'alcohol': 0},
    ]);
  });

  testWidgets('edit never offers placeholder data for saving', (tester) async {
    final notifier = FakeProfileNotifier(placeholderProfile)
      ..afterRefresh = savedProfile;
    await tester.pumpWidget(bodyInfoApp(const EditBodyInfoScreen(), notifier));
    await tester.pumpAndSettle();
    expect(find.text('Lưu thay đổi'), findsNothing);
    await tapAndSettle(tester, 'Thử lại');
    expect(find.text('Lưu thay đổi'), findsOneWidget);
  });

  testWidgets('edit keeps changes after a failed save and asks before leaving',
      (tester) async {
    final notifier = FakeProfileNotifier(savedProfile)..fail = true;
    await tester.pumpWidget(bodyInfoApp(const EditBodyInfoScreen(), notifier));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, 'Nam');
    await tapAndSettle(tester, 'Lưu thay đổi');
    expect(find.text('TRANG CHU'), findsNothing);
    expect(notifier.saves, [
      {'gender': 'male'},
    ]);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    await tapAndSettle(tester, 'Sửa tiếp');
    expect(find.text('Sửa thông tin'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tapAndSettle(tester, 'Bỏ thay đổi');
    expect(find.text('TRANG CHU'), findsOneWidget);
  });
}
