import 'package:flutter/material.dart';

import '../../../core/hydration/water_goal.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Public, plain-language explanation of how Wafubi derives a daily drink goal.
/// Mirrors aquatrack_backend/aquatrack-water-formula.md and computes its worked
/// example directly via calculateWaterGoal().
void showWaterFormulaInfoSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.overlay,
    builder: (_) => const _WaterFormulaSheet(),
  );
}

String _formatMl(int ml) {
  final sign = ml < 0 ? '−' : '';
  final digits = ml.abs().toString().replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]}.',
      );
  return '$sign$digits ml';
}

String _formatSignedMl(int ml) {
  final prefix = ml >= 0 ? '+' : '−';
  final digits = ml.abs().toString().replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]}.',
      );
  return '$prefix$digits ml';
}

String _partLabel(String id) {
  switch (id) {
    case 'base':
      return 'Mức nền';
    case 'weight':
      return 'Cân nặng';
    case 'activity':
      return 'Vận động và công việc';
    case 'climate':
      return 'Thời tiết nóng ẩm';
    case 'pregnant':
      return 'Mang thai';
    case 'lactating':
      return 'Cho con bú';
    default:
      return id;
  }
}

String _buildWorkedExampleText() {
  final result = calculateWaterGoal(
    gender: 'male',
    age: 28,
    weightKg: 75,
    activityLevel: 'active',
    jobType: 'mixed',
  );
  final lines = <String>[
    'Nam, 28 tuổi, 75 kg, năng động, công việc hỗn hợp',
    '',
  ];
  for (final part in result.breakdown) {
    final label = _partLabel(part.id).padRight(22);
    final value =
        part.id == 'base' ? _formatMl(part.ml) : _formatSignedMl(part.ml);
    lines.add('$label = $value');
  }
  final liters =
      (result.totalMl / 1000).toStringAsFixed(2).replaceAll('.', ',');
  final cups = (result.totalMl / 250).round();
  lines.add('Làm tròn 50 ml         = ${_formatMl(result.totalMl)}');
  lines.add('Khoảng $liters lít ($cups cốc 250 ml)');
  return lines.join('\n');
}

class _WaterFormulaSheet extends StatelessWidget {
  const _WaterFormulaSheet();

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.88;
    final exampleText = _buildWorkedExampleText();

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.sheetTop,
        border: Border(
          top: BorderSide(color: AppColors.borderColor, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: 36,
              height: 4,
              decoration: const BoxDecoration(
                color: AppColors.disabled,
                borderRadius: AppRadius.pill,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Row(
                children: [
                  const Icon(
                    Icons.water_drop_outlined,
                    color: AppColors.cyan,
                    size: 22,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: const Text(
                        'Cách Wafubi tính mục tiêu nước',
                        style: AppTextStyles.headlineSmall,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _Intro(),
                    const SizedBox(height: AppSpacing.lg),
                    const _SectionTitle('Điều gì làm tăng mục tiêu'),
                    const SizedBox(height: AppSpacing.sm),
                    const _Component(
                      label: 'Mức nền theo tuổi và giới tính',
                      value: '1.200 đến 2.000 ml',
                      note: 'Theo khuyến nghị của Cơ quan An toàn Thực phẩm '
                          'châu Âu (EFSA). Từ 14 tuổi: Nam 2.000 ml, Nữ/Khác '
                          '1.600 ml. Trẻ 9 đến 13 tuổi: 1.600 / 1.500 ml. Dưới '
                          '9 tuổi: 1.200 ml.',
                    ),
                    const _Component(
                      label: 'Cân nặng',
                      value: '+9,75 ml / kg',
                      note: 'Cân nặng cao hơn 70 kg (nam) hoặc 60 kg (nữ/khác) '
                          'sẽ cộng thêm. Mục tiêu không giảm xuống dưới mức nền.',
                    ),
                    const _Component(
                      label: 'Vận động và công việc',
                      value: 'tối đa +584 ml',
                      note: 'Càng vận động nhiều hoặc làm việc tốn sức, mục '
                          'tiêu càng cao, tối đa khoảng +580 ml.',
                    ),
                    const _Component(
                      label: 'Thời tiết nóng ẩm',
                      value: '+300 ml',
                      note: 'Ước tính riêng của Wafubi cho thời tiết nóng ẩm ở '
                          'Việt Nam (áp dụng từ 14 tuổi trở lên).',
                    ),
                    const _Component(
                      label: 'Mang thai hoặc cho con bú',
                      value: '+300 / +700 ml',
                      note: 'Chọn cả hai chỉ cộng 700 ml. Trẻ dưới 14 tuổi giữ '
                          'nguyên mức nền.',
                    ),
                    const _Component(
                      label: 'Giới hạn từ 14 tuổi trở lên',
                      value: '1.500 đến 4.000 ml',
                      note: 'Ước tính riêng của Wafubi để giữ mục tiêu trong '
                          'khoảng hợp lý, làm tròn đến 50 ml gần nhất. Cà phê, '
                          'rượu bia và rau củ không làm đổi mục tiêu.',
                    ),
                    const SizedBox(height: AppSpacing.md),
                    const _SectionTitle('Cách tính từng loại đồ uống'),
                    const SizedBox(height: AppSpacing.sm),
                    const _Component(
                      label: 'Nước lọc, trà, cà phê, nước thể thao',
                      value: '100%',
                      note: 'Trà và cà phê uống điều độ vẫn giúp bù nước tương '
                          'đương nước lọc.',
                    ),
                    const _Component(
                      label: 'Nước ép, đồ uống khác, sinh tố',
                      value: '90%, 90%, 85%',
                      note: 'Ước lượng gần đúng theo lượng nước có trong đồ uống.',
                    ),
                    const SizedBox(height: AppSpacing.md),
                    const _SectionTitle('Ví dụ thực tế'),
                    const SizedBox(height: AppSpacing.xs),
                    _CodeBox(exampleText),
                    const SizedBox(height: AppSpacing.lg),
                    const _SectionTitle('Lưu ý khi uống'),
                    const SizedBox(height: AppSpacing.xs),
                    const Text(
                      'Con số này chỉ là gợi ý tham khảo. Cảm giác khát của cơ '
                      'thể luôn quan trọng.\n'
                      'Chia nhỏ lượng nước trong ngày. Không uống quá khoảng '
                      '1 lít trong 1 giờ.',
                      style: AppTextStyles.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    const _Disclaimer(),
                    const SizedBox(height: AppSpacing.lg),
                    const _SectionTitle('Nguồn tham khảo'),
                    const SizedBox(height: AppSpacing.xs),
                    const Text(
                      'Gandy 2015 (Bảng 1): mức nước uống khuyến nghị theo '
                      'tuổi, giới tính, thai kỳ và cho con bú.\n'
                      'Yamada và cộng sự 2022 (Science, 5.604 người): mức tăng '
                      'nhu cầu nước theo cân nặng, vận động và thời tiết nóng.\n'
                      'Killer và cộng sự 2014 (PLoS ONE): uống cà phê điều độ '
                      'không gây mất nước.\n'
                      'Maughan và cộng sự 2016 (AJCN): so sánh khả năng giữ '
                      'nước giữa nước lọc, trà, cà phê, nước ép và nước thể thao.',
                      style: AppTextStyles.labelSmall,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Mục tiêu hằng ngày của Wafubi là lượng đồ uống mỗi ngày (nước lọc, trà, '
      'cà phê, nước ép, sinh tố), không tính nước có sẵn trong thức ăn. '
      'Con số này là mức gợi ý dựa trên các nghiên cứu về nhu cầu nước.',
      style: AppTextStyles.bodyMedium,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyles.titleSmall.copyWith(
        color: AppColors.cyanLight,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _CodeBox extends StatelessWidget {
  final String text;
  const _CodeBox(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: AppRadius.surfaceAll,
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Text(
        text,
        style: AppTextStyles.labelSmall.copyWith(
          color: AppColors.cyanLight,
          fontFeatures: AppTextStyles.tabularFigures,
          height: 1.55,
        ),
      ),
    );
  }
}

class _Component extends StatelessWidget {
  final String label;
  final String value;
  final String note;
  const _Component({
    required this.label,
    required this.value,
    required this.note,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 7),
            decoration: const BoxDecoration(
              color: AppColors.cyan,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: AppTextStyles.titleSmall.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      value,
                      style: AppTextStyles.labelMedium.copyWith(
                        color: AppColors.cyanLight,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  note,
                  style: AppTextStyles.labelSmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: AppRadius.surfaceAll,
        border: Border.all(
          color: AppColors.warning.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: AppColors.warning,
            size: 18,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Nếu bạn có bệnh thận hoặc tim mạch, con số trong ứng dụng chỉ '
              'là mức nền tham khảo chung, không phải giới hạn điều trị. '
              'Hãy uống theo đúng lượng nước bác sĩ của bạn chỉ định.',
              style: AppTextStyles.labelSmall.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
