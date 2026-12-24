import 'package:flutter/material.dart';

import '../../../core/hydration/water_goal.dart';
import '../providers/profile_provider.dart';

/// One selectable answer. [id] is the value the server stores.
class BodyOption {
  final String id;
  final String label;
  final String? description;
  final IconData? icon;

  const BodyOption(this.id, this.label, [this.description, this.icon]);
}

const genderOptions = [
  BodyOption('female', 'Nữ'),
  BodyOption('male', 'Nam'),
  BodyOption('other', 'Khác'),
];

const activityOptions = [
  BodyOption('sedentary', 'Ít vận động', 'Ngồi nhiều, hiếm khi tập',
      Icons.weekend_outlined),
  BodyOption('light', 'Nhẹ nhàng', 'Đi bộ hoặc tập nhẹ vài lần mỗi tuần',
      Icons.directions_walk_rounded),
  BodyOption('moderate', 'Vừa phải', 'Tập 3 đến 4 buổi mỗi tuần',
      Icons.directions_run_rounded),
  BodyOption('active', 'Năng động', 'Tập gần như mỗi ngày',
      Icons.fitness_center_rounded),
  BodyOption('athlete', 'Rất năng động', 'Vận động viên hoặc tập nặng mỗi ngày',
      Icons.directions_bike_rounded),
];

const jobOptions = [
  BodyOption('office', 'Văn phòng', 'Ngồi là chính', Icons.computer_rounded),
  BodyOption('mixed', 'Vừa ngồi vừa đi', 'Bán hàng, giảng dạy, đi lại nhiều',
      Icons.storefront_outlined),
  BodyOption('field', 'Ngoài trời', 'Giao hàng, làm việc dưới nắng',
      Icons.wb_sunny_outlined),
  BodyOption('manual', 'Lao động tay chân', 'Xây dựng, bốc vác, làm nông',
      Icons.construction_rounded),
  BodyOption('sport', 'Thể thao chuyên nghiệp', 'Tập luyện cường độ cao',
      Icons.sports_soccer_rounded),
];

const healthOptions = [
  BodyOption('pregnant', 'Đang mang thai'),
  BodyOption('lactating', 'Đang cho con bú'),
  BodyOption('kidney', 'Bệnh thận'),
  BodyOption('heart', 'Bệnh tim mạch'),
  BodyOption('hypertension', 'Cao huyết áp'),
  BodyOption('diabetes', 'Tiểu đường'),
  BodyOption('gout', 'Gout'),
];

const veggieOptions = [
  BodyOption('low', 'Ít'),
  BodyOption('mid', 'Vừa'),
  BodyOption('high', 'Nhiều'),
];

/// Everything the drink goal depends on, as edited on screen.
@immutable
class BodyInfo {
  static const int minAge = 10, maxAge = 100;
  static const double minHeight = 130, maxHeight = 210;
  static const double minWeight = 30, maxWeight = 150;
  static const Set<String> _notForMen = {'pregnant', 'lactating'};

  /// Null until the person answers; never guessed.
  final String? gender;
  final int age;
  final int height;
  final double weight;
  final String activity;
  final String job;
  final Set<String> health;

  const BodyInfo({
    this.gender,
    this.age = 25,
    this.height = 165,
    this.weight = 60,
    this.activity = defaultActivity,
    this.job = defaultJob,
    this.health = const {},
  });

  factory BodyInfo.fromProfile(ProfileState profile) => BodyInfo(
        gender: profile.gender,
        age: (profile.age ?? 25).clamp(minAge, maxAge),
        height:
            (profile.height ?? 165).clamp(minHeight.toInt(), maxHeight.toInt()),
        weight: (profile.weight ?? 60).clamp(minWeight, maxWeight).toDouble(),
        activity: normalizeActivityLevel(profile.activityLevel),
        job: normalizeJobType(profile.jobType),
        health: normalizeHealthConditions(profile.healthConditions)
            .difference({'none'}),
      );

  WaterGoalResult get goal => calculateWaterGoal(
        gender: gender,
        age: age,
        weightKg: weight,
        activityLevel: activity,
        jobType: job,
        healthConditions: health,
      );

  /// The server's list is never empty.
  List<String> get healthIds => health.isEmpty ? ['none'] : health.toList();

  List<BodyOption> get visibleHealthOptions => [
        for (final option in healthOptions)
          if (gender != 'male' ||
              !_notForMen.contains(option.id) ||
              health.contains(option.id))
            option,
      ];

  BodyInfo copyWith({
    String? gender,
    int? age,
    int? height,
    double? weight,
    String? activity,
    String? job,
    Set<String>? health,
  }) =>
      BodyInfo(
        gender: gender ?? this.gender,
        age: age ?? this.age,
        height: height ?? this.height,
        weight: weight ?? this.weight,
        activity: activity ?? this.activity,
        job: job ?? this.job,
        health: health ??
            (gender == 'male'
                ? this.health.difference(_notForMen)
                : this.health),
      );

  BodyInfo toggleHealth(String id) => copyWith(
        health:
            health.contains(id) ? health.difference({id}) : health.union({id}),
      );

  String get bodySummary => [
        if (gender != null) labelOf(genderOptions, gender!),
        '$age tuổi',
        '$height cm',
        '${formatKg(weight)} kg',
      ].join(', ');

  String get lifestyleSummary =>
      '${labelOf(activityOptions, activity)}, công việc '
      '${labelOf(jobOptions, job).toLowerCase()}';

  String get healthSummary => health.isEmpty
      ? 'Không có gì cần lưu ý'
      : health.map((id) => labelOf(healthOptions, id)).join(', ');

  @override
  bool operator ==(Object other) =>
      other is BodyInfo &&
      other.gender == gender &&
      other.age == age &&
      other.height == height &&
      other.weight == weight &&
      other.activity == activity &&
      other.job == job &&
      other.health.length == health.length &&
      other.health.containsAll(health);

  @override
  int get hashCode => Object.hash(gender, age, height, weight, activity, job,
      Object.hashAllUnordered(health));
}

String labelOf(List<BodyOption> options, String id) {
  for (final option in options) {
    if (option.id == id) return option.label;
  }
  return id;
}

/// `60` or `60,5`, the way Vietnamese writes decimals.
String formatKg(double kg) {
  final text = kg.toStringAsFixed(1);
  return (text.endsWith('.0') ? text.substring(0, text.length - 2) : text)
      .replaceAll('.', ',');
}

/// Rows that explain a goal and add up to it exactly.
List<(String, int)> explainGoal(WaterGoalResult goal) {
  const labels = {
    'base': 'Mức nền theo tuổi và giới tính',
    'weight': 'Cân nặng',
    'activity': 'Vận động và công việc',
    'climate': 'Thời tiết nóng ẩm',
    'pregnant': 'Mang thai',
    'lactating': 'Cho con bú',
  };
  final rows = [
    for (final part in goal.breakdown) (labels[part.id] ?? part.id, part.ml),
  ];
  final rest = goal.totalMl - rows.fold<int>(0, (sum, row) => sum + row.$2);
  if (rest != 0) {
    rows.add(
        (rest.abs() <= roundStepMl ? 'Làm tròn' : 'Giới hạn của app', rest));
  }
  return rows;
}
