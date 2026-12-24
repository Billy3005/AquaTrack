import 'dart:convert';
import 'dart:io';

import 'package:aquatrack_app/core/constants/app_constants.dart';
import 'package:aquatrack_app/core/hydration/water_goal.dart';
import 'package:aquatrack_app/core/models/drink_type.dart';
import 'package:aquatrack_app/features/home/widgets/water_formula_info_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

File _resolveVectorsFile() {
  for (final candidate in [
    '../docs/water-goal-vectors.json',
    'docs/water-goal-vectors.json',
  ]) {
    final file = File(candidate);
    if (file.existsSync()) return file;
  }
  fail(
    'Could not locate docs/water-goal-vectors.json from ${Directory.current.path}',
  );
}

void main() {
  group('Shared water goal vectors', () {
    final raw = jsonDecode(_resolveVectorsFile().readAsStringSync())
        as Map<String, dynamic>;
    final vectors = (raw['vectors'] as List<dynamic>)
        .cast<Map<String, dynamic>>();

    test('loads at least 25 shared vectors', () {
      expect(vectors.length, greaterThanOrEqualTo(25));
    });

    for (final v in vectors) {
      final name = v['name'] as String;
      test(name, () {
        final input = v['input'] as Map<String, dynamic>;
        final result = calculateWaterGoal(
          gender: input['gender'] as String?,
          age: input['age'] as int,
          weightKg: (input['weight_kg'] as num).toDouble(),
          activityLevel: input['activity_level'] as String?,
          jobType: input['job_type'] as String?,
          healthConditions: (input['health_conditions'] as List<dynamic>)
              .cast<String>(),
        );

        expect(result.totalMl, v['expected_ml'], reason: name);
        expect(
          result.needsMedicalAdvice,
          v['needs_medical_advice'],
          reason: name,
        );
        expect(result.breakdown, isNotEmpty, reason: name);
        expect(result.breakdown.first.id, 'base', reason: name);
      });
    }
  });

  group('Drink hydration factors', () {
    test('AppConstants.hydrationCoeff matches shared evidence-based set', () {
      expect(AppConstants.hydrationCoeff, {
        'water': 1.00,
        'tea': 1.00,
        'coffee': 1.00,
        'sports_drink': 1.00,
        'juice': 0.90,
        'smoothie': 0.85,
        'other': 0.90,
      });
    });

    test('DrinkType enum matches AppConstants.hydrationCoeff', () {
      expect(DrinkType.water.hydrationCoeff, 1.0);
      expect(DrinkType.tea.hydrationCoeff, 1.0);
      expect(DrinkType.coffee.hydrationCoeff, 1.0);
      expect(DrinkType.juice.hydrationCoeff, 0.9);
      expect(DrinkType.smoothie.hydrationCoeff, 0.85);
    });
  });

  testWidgets('WaterFormulaInfoSheet shows computed example and medical notice',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showWaterFormulaInfoSheet(context),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final expectedExample = calculateWaterGoal(
      gender: 'male',
      age: 28,
      weightKg: 75,
      activityLevel: 'active',
      jobType: 'mixed',
    );
    final formattedTotal = expectedExample.totalMl.toString().replaceAllMapped(
          RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]}.',
        );

    expect(find.textContaining('${formattedTotal}ml'), findsOneWidget);
    expect(find.textContaining('1 lít trong 1 giờ'), findsOneWidget);
    expect(find.textContaining('bệnh thận hoặc tim mạch'), findsOneWidget);
    expect(
      find.textContaining('Cơ quan An toàn Thực phẩm châu Âu (EFSA)'),
      findsOneWidget,
    );
    expect(find.textContaining('thần kinh'), findsNothing);
    expect(find.textContaining('PAL'), findsNothing);
    expect(find.textContaining('hydrat hóa'), findsNothing);
    expect(find.textContaining('Hệ số'), findsNothing);
    expect(find.textContaining('EFSA Fluid Adequate Intakes'), findsNothing);
  });
}
