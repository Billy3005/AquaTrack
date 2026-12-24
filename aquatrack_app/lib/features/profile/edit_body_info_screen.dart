import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/hydration/water_goal.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/logger.dart';
import '../../shared/widgets/ui/ui.dart';
import '../home/widgets/home_formatters.dart';
import 'body_info/body_info.dart';
import 'body_info/body_info_fields.dart';
import 'providers/profile_provider.dart';

/// Edit body info and habits. Sends only what changed, and says beforehand
/// what the save does to the daily goal.
class EditBodyInfoScreen extends ConsumerStatefulWidget {
  const EditBodyInfoScreen({super.key});

  @override
  ConsumerState<EditBodyInfoScreen> createState() => _EditBodyInfoScreenState();
}

class _EditBodyInfoScreenState extends ConsumerState<EditBodyInfoScreen> {
  BodyInfo? _saved;
  late ProfileState _profile;
  late BodyInfo _info;
  String? _veggie;
  int _coffee = 0;
  int _alcohol = 0;
  bool _dietTouched = false;
  bool _saving = false;
  bool _reloading = false;

  /// Fill the form once, when the real profile has arrived. Later refreshes
  /// must not throw away what is being edited.
  void _fillFrom(ProfileState profile) {
    if (_saved != null || !profile.isLoaded) return;
    _profile = profile;
    _info = _saved = BodyInfo.fromProfile(profile);
    _veggie = switch (profile.veggieIntake) {
      final String saved => normalizeVeggieIntake(saved),
      null => null,
    };
    _coffee = (profile.coffeeCupsPerDay ?? 0).clamp(0, 10);
    _alcohol = (profile.alcoholUnitsPerDay ?? 0).clamp(0, 10);
  }

  bool get _bodyChanged => _info != _saved;
  bool get _changed => _bodyChanged || _dietTouched;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      // Send a body field when it changed, or when the account never had it
      // and the form was showing a starting value. A habits-only edit sends
      // none, because any body field makes the server recalculate the goal.
      final saved = _saved!;
      bool same(Object? a, Object? b) =>
          a is Set && b is Set ? setEquals(a, b) : a == b;
      T? changed<T>(T now, T before, Object? stored) =>
          _bodyChanged && (!same(now, before) || stored == null) ? now : null;
      await ref.read(profileNotifierProvider.notifier).updateBodyInfo(
            gender:
                changed<String?>(_info.gender, saved.gender, _profile.gender),
            age: changed(_info.age, saved.age, _profile.age),
            height: changed(_info.height, saved.height, _profile.height),
            weight: changed(_info.weight, saved.weight, _profile.weight),
            activityLevel:
                changed(_info.activity, saved.activity, _profile.activityLevel),
            jobType: changed(_info.job, saved.job, _profile.jobType),
            healthConditions: changed(_info.health, saved.health,
                        _profile.healthConditions) ==
                    null
                ? null
                : _info.healthIds,
            veggieIntake: _dietTouched ? _veggie : null,
            coffeeCupsPerDay: _dietTouched ? _coffee : null,
            alcoholUnitsPerDay: _dietTouched ? _alcohol : null,
          );
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'Đã lưu thông tin của bạn.');
      Navigator.of(context).pop();
    } catch (e) {
      AppLogger.error('EditBodyInfo', 'Save failed', e);
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnackBar.showError(
        context,
        'Chưa lưu được. Kiểm tra mạng rồi thử lại.',
      );
    }
  }

  Future<void> _reload() async {
    setState(() => _reloading = true);
    await ref.read(profileNotifierProvider.notifier).refreshProfile();
    if (mounted) setState(() => _reloading = false);
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bỏ thay đổi?'),
        content: const Text('Những gì bạn vừa sửa sẽ không được lưu.'),
        actions: [
          AppButton.text(
            label: 'Sửa tiếp',
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppButton.text(
            label: 'Bỏ thay đổi',
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  void _update(BodyInfo info) => setState(() => _info = info);

  void _updateDiet(VoidCallback change) => setState(() {
        change();
        _dietTouched = true;
      });

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileNotifierProvider);
    _fillFrom(profile);
    final ready = _saved != null;

    return PopScope(
      canPop: !_saving && (!ready || !_changed),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _confirmLeave();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const AppScreenHeader(title: 'Sửa thông tin'),
                          const SizedBox(height: AppSpacing.xl),
                          if (ready)
                            ..._fields()
                          else
                            AppErrorState(
                              title: 'Chưa tải được thông tin của bạn',
                              message: 'Cần có mạng để xem và sửa thông tin.',
                              isRetrying: _reloading,
                              onRetry: _reload,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (ready) _bottomBar(profile.dailyGoalMl),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _fields() => [
        BodySection(
          title: 'Giới tính',
          child: OptionPills(
            options: genderOptions,
            selected: {if (_info.gender != null) _info.gender!},
            onTap: (id) => _update(_info.copyWith(gender: id)),
          ),
        ),
        MeasureFields(info: _info, onChanged: _update),
        const SizedBox(height: AppSpacing.sm),
        BodySection(
          title: 'Bạn tập luyện thế nào?',
          child: OptionList(
            options: activityOptions,
            selected: _info.activity,
            onChanged: (id) => _update(_info.copyWith(activity: id)),
          ),
        ),
        BodySection(
          title: 'Công việc hằng ngày',
          child: OptionList(
            options: jobOptions,
            selected: _info.job,
            onChanged: (id) => _update(_info.copyWith(job: id)),
          ),
        ),
        BodySection(
          title: 'Sức khoẻ',
          hint: 'Chọn những mục đúng với bạn, hoặc để trống.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OptionPills(
                options: _info.visibleHealthOptions,
                selected: _info.health,
                onTap: (id) => _update(_info.toggleHealth(id)),
              ),
              if (_info.goal.needsMedicalAdvice) ...[
                const SizedBox(height: AppSpacing.sm),
                const MedicalNotice(),
              ],
            ],
          ),
        ),
        BodySection(
          title: 'Thói quen ăn uống',
          hint: 'Để bạn tự theo dõi. Phần này không làm đổi mục tiêu nước.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSurface(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    CountField(
                      label: 'Cà phê',
                      unit: 'cốc mỗi ngày',
                      showDivider: true,
                      value: _coffee,
                      onChanged: (v) => _updateDiet(() => _coffee = v),
                    ),
                    CountField(
                      label: 'Rượu bia',
                      unit: 'lon hoặc ly mỗi ngày',
                      value: _alcohol,
                      onChanged: (v) => _updateDiet(() => _alcohol = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const Text('Rau củ quả', style: AppTextStyles.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              OptionPills(
                options: veggieOptions,
                selected: {if (_veggie != null) _veggie!},
                onTap: (id) => _updateDiet(() => _veggie = id),
              ),
            ],
          ),
        ),
      ];

  Widget _bottomBar(int currentGoal) {
    final newGoal = _info.goal.totalMl;
    final now = HomeFormatters.formatMl(currentGoal);
    final next = HomeFormatters.formatMl(newGoal);
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.dividerColor)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_bodyChanged) ...[
              Text(
                newGoal == currentGoal
                    ? 'Mục tiêu giữ nguyên $now ml mỗi ngày.'
                    : 'Mục tiêu sẽ đổi từ $now thành $next ml mỗi ngày.',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.cyanLight,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            AppButton.primary(
              label: 'Lưu thay đổi',
              expand: true,
              isLoading: _saving,
              onPressed: _changed && !_saving ? _save : null,
            ),
          ],
        ),
      ),
    );
  }
}
