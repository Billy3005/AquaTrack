import 'package:aquatrack_app/shared/widgets/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// What a screen reader stops at, in order; an unnamed stop is an empty string.
List<String> _spoken(WidgetTester tester) => tester.semantics
    .simulatedAccessibilityTraversal()
    .map((node) => node.getSemanticsData().label)
    .toList();

Future<List<String>> _pumpAndListen(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(home: Scaffold(body: Center(child: child))),
  );
  await tester.pumpAndSettle();
  return _spoken(tester);
}

void main() {
  testWidgets('shared controls are read once, and can still be activated', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;

    expect(
      await _pumpAndListen(
        tester,
        AppButton.primary(label: 'Đăng nhập', onPressed: () => taps++),
      ),
      ['Đăng nhập'],
    );
    tester.semantics.tap(find.semantics.byLabel('Đăng nhập'));
    expect(taps, 1);

    expect(
      await _pumpAndListen(
        tester,
        AppPillChoice(label: 'Nữ', selected: true, onTap: () => taps++),
      ),
      ['Nữ'],
    );
    tester.semantics.tap(find.semantics.byLabel('Nữ'));
    expect(taps, 2);

    expect(
      await _pumpAndListen(
        tester,
        AppLevelBar(
          level: 3,
          rankName: 'Suối nhỏ',
          currentXp: 40,
          nextLevelXp: 100,
          onTap: () => taps++,
        ),
      ),
      ['Cấp 3, Suối nhỏ, 40 trên 100 XP'],
    );

    expect(
      await _pumpAndListen(
        tester,
        AppSurface(
          semanticLabel: 'Khung Gợn sóng, 80 xu',
          onTap: () => taps++,
          child: const Text('80'),
        ),
      ),
      ['Khung Gợn sóng, 80 xu'],
    );
    tester.semantics.tap(find.semantics.byLabel('Khung Gợn sóng, 80 xu'));
    expect(taps, 3);

    expect(
      await _pumpAndListen(
        tester,
        const AppListRow(
          semanticLabel: 'Nước 250 mililit lúc 08:00',
          title: 'Nước',
          subtitle: '08:00',
          trailing: Text('250 ml'),
        ),
      ),
      ['Nước 250 mililit lúc 08:00'],
    );
    handle.dispose();
  });

  testWidgets('neighbours are separate stops, never one long sentence', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var backs = 0;
    final spoken = await _pumpAndListen(
      tester,
      Column(
        children: [
          AppScreenHeader(title: 'Cửa hàng', onBack: () => backs++),
          AppSectionHeader(
            title: 'Thông tin cơ thể',
            trailing: AppButton.text(label: 'Chỉnh sửa', onPressed: () {}),
          ),
          const Text('Mục tiêu mỗi ngày'),
          AppButton.text(label: 'Xem cách tính', onPressed: () {}),
        ],
      ),
    );
    expect(spoken, [
      'Quay lại',
      'Cửa hàng',
      'Thông tin cơ thể',
      'Chỉnh sửa',
      'Mục tiêu mỗi ngày',
      'Xem cách tính',
    ]);
    tester.semantics.tap(find.semantics.byLabel('Quay lại'));
    expect(backs, 1);
    handle.dispose();
  });

  testWidgets('without its own label a row is still read from its text', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final spoken = await _pumpAndListen(
      tester,
      AppListRow(title: 'Lời nhắc', subtitle: 'Đang bật', onTap: () {}),
    );
    expect(spoken.join('\n'), 'Lời nhắc\nĐang bật');
    handle.dispose();
  });

  testWidgets('a named switch inside a tappable row keeps its own name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final spoken = await _pumpAndListen(
      tester,
      AppListRow(
        title: 'Buổi sáng',
        onTap: () {},
        trailing: MergeSemantics(
          child: Semantics(
            label: 'Nhắc lúc 08:00, Buổi sáng',
            child: Switch(value: true, onChanged: (_) {}),
          ),
        ),
      ),
    );
    expect(spoken, ['Buổi sáng', 'Nhắc lúc 08:00, Buổi sáng']);
    handle.dispose();
  });

  testWidgets('text fields and sliders are announced by name', (tester) async {
    final handle = tester.ensureSemantics();
    final spoken = await _pumpAndListen(
      tester,
      Column(
        children: [
          Semantics(label: 'Email', child: TextFormField()),
          MergeSemantics(
            child: Semantics(
              label: 'Cân nặng',
              child: Slider(value: 0.5, onChanged: (_) {}),
            ),
          ),
        ],
      ),
    );
    expect(spoken, ['Email', 'Cân nặng']);
    handle.dispose();
  });
}
