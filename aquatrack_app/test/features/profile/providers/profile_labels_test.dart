import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:flutter_test/flutter_test.dart';

ProfileState _state({
  String? activityLevel,
  String? jobType,
  List<String>? healthConditions,
}) {
  return ProfileState(
    userName: 'Tester',
    selectedAvatar: 'giot_nuoc',
    dailyGoalMl: 2300,
    activityLevel: activityLevel,
    jobType: jobType,
    healthConditions: healthConditions,
  );
}

void main() {
  group('ProfileState display labels support both ID families', () {
    test('activityLevelDisplay maps athlete and very_active identically', () {
      expect(_state(activityLevel: 'athlete').activityLevelDisplay,
          'Rất năng động');
      expect(_state(activityLevel: 'very_active').activityLevelDisplay,
          'Rất năng động');
    });

    test('jobTypeDisplay maps field, outdoor, and sport', () {
      expect(_state(jobType: 'field').jobTypeDisplay, 'Ngoài trời');
      expect(_state(jobType: 'outdoor').jobTypeDisplay, 'Ngoài trời');
      expect(
          _state(jobType: 'sport').jobTypeDisplay, 'Thể thao chuyên nghiệp');
    });

    test('healthConditionsDisplay maps kidney and neurological to Bệnh thận',
        () {
      expect(
        _state(healthConditions: ['kidney']).healthConditionsDisplay,
        'Bệnh thận',
      );
      expect(
        _state(healthConditions: ['neurological']).healthConditionsDisplay,
        'Bệnh thận',
      );
      expect(
        _state(healthConditions: ['kidney', 'neurological'])
            .healthConditionsDisplay,
        'Bệnh thận',
      );
      expect(
        _state(healthConditions: ['none', 'heart']).healthConditionsDisplay,
        'Tim mạch',
      );
      expect(
        _state(healthConditions: ['none']).healthConditionsDisplay,
        'Không có',
      );
    });
  });
}
