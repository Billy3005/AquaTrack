import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/logger.dart';
import '../../shared/widgets/brand/water_backdrop.dart';
import '../../shared/widgets/ui/ui.dart';
import '../auth/presentation/providers/auth_providers.dart';
import '../home/widgets/home_formatters.dart';
import '../profile/body_info/body_info.dart';
import '../profile/body_info/body_info_fields.dart';
import '../profile/providers/profile_provider.dart';

/// Four short steps after sign-up that turn body info into a daily goal.
///
/// Only asks what the goal uses. Food and coffee habits do not change it
/// (ADR 0012), so they live in the profile instead.
class BodyInfoScreen extends ConsumerStatefulWidget {
  const BodyInfoScreen({super.key});

  @override
  ConsumerState<BodyInfoScreen> createState() => _BodyInfoScreenState();
}

class _BodyInfoScreenState extends ConsumerState<BodyInfoScreen> {
  static const _stepCount = 4;

  final _scroll = ScrollController();
  BodyInfo _info = const BodyInfo();
  int _step = 0;
  bool _askGender = false;
  bool _saving = false;
  bool _failed = false;

  bool get _isReview => _step == _stepCount - 1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _goTo(int step) {
    setState(() {
      _step = step;
      _failed = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _next() {
    if (_info.gender == null) {
      setState(() => _askGender = true);
      _scroll.jumpTo(0);
      return;
    }
    _isReview ? _save() : _goTo(_step + 1);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await ref.read(profileNotifierProvider.notifier).updateBodyInfo(
            gender: _info.gender,
            age: _info.age,
            height: _info.height,
            weight: _info.weight,
            activityLevel: _info.activity,
            jobType: _info.job,
            healthConditions: _info.healthIds,
          );
      // The stored user must now carry profile_complete = true; a stale copy
      // would start onboarding again the next time the app opens.
      await ref.read(authStateProvider.notifier).refreshUser();
      if (mounted) context.go('/');
    } catch (e) {
      AppLogger.error('Onboarding', 'Failed to save body info', e);
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _update(BodyInfo info) => setState(() => _info = info);

  @override
  Widget build(BuildContext context) {
    return AppBackScope(
      enabled: _step > 0,
      onBack: () {
        if (!_saving) _goTo(_step - 1);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: _isReview ? _review() : _question(),
                  ),
                ),
              ),
            ),
            _bottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _question() {
    final (title, subtitle, fields) = switch (_step) {
      0 => (
          'Đôi nét về bạn',
          'Để tính lượng nước hợp với cơ thể bạn.',
          _bodyFields(),
        ),
      1 => (
          'Nhịp sống của bạn',
          'Vận động càng nhiều, bạn càng cần uống nhiều hơn.',
          _lifestyleFields(),
        ),
      _ => (
          'Có gì cần lưu ý không?',
          'Chọn những mục đúng với bạn. Không có thì bấm "Tiếp tục".',
          _healthFields(),
        ),
    };
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _progress(),
            const SizedBox(height: AppSpacing.lg),
            Semantics(
              container: true,
              header: true,
              child: Text(title, style: AppTextStyles.displayMedium),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              subtitle,
              style: AppTextStyles.bodyLarge.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            ...fields,
          ],
        ),
      ),
    );
  }

  Widget _progress() {
    return Row(
      children: [
        if (_step > 0) ...[
          IconButton(
            onPressed: _saving ? null : () => _goTo(_step - 1),
            tooltip: 'Quay lại',
            icon: const Icon(Icons.arrow_back_rounded),
            style: IconButton.styleFrom(
              backgroundColor: AppColors.surface,
              foregroundColor: AppColors.textPrimary,
              minimumSize: const Size.square(AppSpacing.minTouchTarget),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Bước ${_step + 1} trên $_stepCount',
                style: AppTextStyles.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: AppRadius.pill,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: (_step + 1) / _stepCount),
                    duration: AppMotion.resolve(context, AppMotion.standard),
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 6,
                      color: AppColors.cyan,
                      backgroundColor: AppColors.surfaceLight,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _bodyFields() => [
        BodySection(
          title: 'Giới tính',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OptionPills(
                options: genderOptions,
                selected: {if (_info.gender != null) _info.gender!},
                onTap: (id) => _update(_info.copyWith(gender: id)),
              ),
              if (_askGender && _info.gender == null) ...[
                const SizedBox(height: AppSpacing.xs),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    'Chọn một mục để tính được mức nền.',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        MeasureFields(info: _info, onChanged: _update),
      ];

  List<Widget> _lifestyleFields() => [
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
      ];

  List<Widget> _healthFields() => [
        OptionPills(
          options: _info.visibleHealthOptions,
          selected: _info.health,
          onTap: (id) => _update(_info.toggleHealth(id)),
        ),
        if (_info.goal.needsMedicalAdvice) ...[
          const SizedBox(height: AppSpacing.lg),
          const MedicalNotice(),
        ],
      ];

  Widget _review() {
    final goal = _info.goal;
    final cups = (goal.totalMl / 250).round();
    final surfaceY = MediaQuery.paddingOf(context).top + 104;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 90, end: 0),
          duration: AppMotion.resolve(context, AppMotion.waterRise),
          curve: AppMotion.waterCurve,
          builder: (context, offset, child) => CustomPaint(
            painter: WaterBackdropPainter(surfaceY: surfaceY + offset),
            child: child,
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _progress(),
                  const SizedBox(height: 52),
                  Semantics(
                    container: true,
                    header: true,
                    child: Text(
                      'Mỗi ngày bạn nên uống khoảng',
                      style: AppTextStyles.bodyLarge.copyWith(
                        color: AppColors.cyanLight,
                      ),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${HomeFormatters.formatMl(goal.totalMl)} ml',
                      style: AppTextStyles.waterAmount.copyWith(fontSize: 56),
                    ),
                  ),
                  Text(
                    'Khoảng $cups cốc 250 ml.',
                    style: AppTextStyles.bodyLarge,
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (goal.needsMedicalAdvice) ...[
                const MedicalNotice(),
                const SizedBox(height: AppSpacing.xl),
              ],
              BodySection(
                title: 'Vì sao là con số này',
                hint: 'Chỉ tính đồ uống, chưa tính nước trong thức ăn.',
                child: Column(
                  children: [
                    for (final (label, ml) in explainGoal(goal))
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xxs,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                label,
                                style: AppTextStyles.bodyMedium,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Text(
                              '${HomeFormatters.formatMl(ml)} ml',
                              style: AppTextStyles.titleMedium,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              BodySection(
                title: 'Thông tin của bạn',
                hint: 'Chạm vào để sửa. Sau này bạn đổi lại trong Hồ sơ.',
                child: AppSurface(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _summaryRow('Cơ thể', _info.bodySummary, 0),
                      _summaryRow('Nhịp sống', _info.lifestyleSummary, 1),
                      _summaryRow('Sức khoẻ', _info.healthSummary, 2),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryRow(String title, String value, int step) => AppListRow(
        title: title,
        subtitle: value,
        showDivider: step < 2,
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: AppColors.textSecondary,
        ),
        onTap: _saving ? null : () => _goTo(step),
      );

  Widget _bottomBar() {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.dividerColor)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_failed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          'Chưa lưu được. Kiểm tra mạng rồi thử lại.',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    ),
                  AppButton.primary(
                    label: !_isReview
                        ? 'Tiếp tục'
                        : _failed
                            ? 'Thử lại'
                            : 'Dùng mục tiêu này',
                    expand: true,
                    isLoading: _saving,
                    onPressed: _saving ? null : _next,
                  ),
                  if (_failed)
                    AppButton.text(
                      label: 'Để sau, vào app trước',
                      onPressed: () => context.go('/'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
