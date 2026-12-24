import 'package:flutter/material.dart';

import '../../../core/hydration/water_goal.dart';
import '../../../core/theme/app_colors.dart';

/// Public, plain-language explanation of how Wafubi derives a daily drink goal.
/// Mirrors aquatrack_backend/aquatrack-water-formula.md and computes its worked
/// example directly via calculateWaterGoal().
void showWaterFormulaInfoSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _WaterFormulaSheet(),
  );
}

const _cyan = Color(0xFF38BDF8);
const _cyanSoft = Color(0xFF7DD3FC);

String _formatMl(int ml) {
  final sign = ml < 0 ? '−' : '';
  final digits = ml.abs().toString().replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]}.',
      );
  return '$sign${digits}ml';
}

String _formatSignedMl(int ml) {
  final prefix = ml >= 0 ? '+' : '−';
  final digits = ml.abs().toString().replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]}.',
      );
  return '$prefix${digits}ml';
}

String _partLabel(String id) {
  switch (id) {
    case 'base':
      return 'Mức nền';
    case 'weight':
      return 'Cân nặng';
    case 'activity':
      return 'Vận động & công việc';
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
    'Nam · 28 tuổi · 75kg · năng động · hỗn hợp',
    '',
  ];
  for (final part in result.breakdown) {
    final label = _partLabel(part.id).padRight(20);
    final value =
        part.id == 'base' ? _formatMl(part.ml) : _formatSignedMl(part.ml);
    lines.add('$label = $value');
  }
  final liters =
      (result.totalMl / 1000).toStringAsFixed(2).replaceAll('.', ',');
  final cups = (result.totalMl / 250).round();
  lines.add('──────────────────────────────');
  lines.add('Làm tròn 50ml        = ${_formatMl(result.totalMl)}');
  lines.add('≈ $liters lít · khoảng $cups cốc 250ml');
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
        color: AppColors.nightBase,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Icon(Icons.water_drop, color: _cyan, size: 22),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Cách Wafubi tính mục tiêu nước',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Intro(),
                  const SizedBox(height: 20),
                  const _SectionTitle('Điều gì làm tăng mục tiêu'),
                  const SizedBox(height: 10),
                  const _Component(
                    label: 'Mức nền theo tuổi và giới tính',
                    value: '1.200–2.000ml',
                    note: 'Theo khuyến nghị của Cơ quan An toàn Thực phẩm '
                        'châu Âu (EFSA). Từ 14 tuổi: Nam 2.000ml, Nữ/Khác '
                        '1.600ml. Trẻ 9–13 tuổi: 1.600 / 1.500ml. Dưới 9 tuổi: '
                        '1.200ml.',
                  ),
                  const _Component(
                    label: 'Cân nặng',
                    value: '+9,75ml / kg',
                    note: 'Cân nặng cao hơn 70kg (nam) hoặc 60kg (nữ/khác) sẽ '
                        'cộng thêm. Mục tiêu không giảm xuống dưới mức nền.',
                  ),
                  const _Component(
                    label: 'Vận động và công việc',
                    value: 'tối đa +584ml',
                    note: 'Càng vận động nhiều hoặc làm việc tốn sức, mục tiêu '
                        'càng cao, tối đa khoảng +580ml.',
                  ),
                  const _Component(
                    label: 'Thời tiết nóng ẩm',
                    value: '+300ml',
                    note: 'Ước tính riêng của Wafubi cho thời tiết nóng ẩm ở '
                        'Việt Nam (áp dụng từ 14 tuổi trở lên).',
                  ),
                  const _Component(
                    label: 'Mang thai hoặc cho con bú',
                    value: '+300 / +700ml',
                    note: 'Chọn cả hai chỉ cộng 700ml. Trẻ dưới 14 tuổi giữ '
                        'nguyên mức nền.',
                  ),
                  const _Component(
                    label: 'Giới hạn từ 14 tuổi trở lên',
                    value: '1.500–4.000ml',
                    note: 'Ước tính riêng của Wafubi để giữ mục tiêu trong '
                        'khoảng hợp lý, làm tròn đến 50ml gần nhất. Cà phê, '
                        'rượu bia và rau củ không làm đổi mục tiêu.',
                  ),
                  const SizedBox(height: 16),
                  const _SectionTitle('Cách tính từng loại đồ uống'),
                  const SizedBox(height: 10),
                  const _Component(
                    label: 'Nước lọc, trà, cà phê, nước thể thao',
                    value: '100%',
                    note: 'Trà và cà phê uống điều độ vẫn giúp bù nước tương '
                        'đương nước lọc.',
                  ),
                  const _Component(
                    label: 'Nước ép · Đồ uống khác · Sinh tố',
                    value: '90% · 90% · 85%',
                    note: 'Ước lượng gần đúng theo lượng nước có trong đồ uống.',
                  ),
                  const SizedBox(height: 16),
                  const _SectionTitle('Ví dụ thực tế'),
                  const SizedBox(height: 8),
                  _CodeBox(exampleText),
                  const SizedBox(height: 20),
                  const _SectionTitle('Lưu ý khi uống'),
                  const SizedBox(height: 8),
                  const Text(
                    '• Con số này chỉ là gợi ý tham khảo. Cảm giác khát của '
                    'cơ thể luôn quan trọng.\n'
                    '• Chia nhỏ lượng nước trong ngày. Không uống quá khoảng '
                    '1 lít trong 1 giờ.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                      height: 1.55,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _Disclaimer(),
                  const SizedBox(height: 20),
                  const _SectionTitle('Nguồn tham khảo'),
                  const SizedBox(height: 8),
                  const Text(
                    '• Gandy 2015 (Bảng 1) — mức nước uống khuyến nghị theo '
                    'tuổi, giới tính, thai kỳ và cho con bú\n'
                    '• Yamada và cộng sự 2022 (Science, 5.604 người) — mức '
                    'tăng nhu cầu nước theo cân nặng, vận động và thời tiết nóng\n'
                    '• Killer và cộng sự 2014 (PLoS ONE) — uống cà phê điều độ '
                    'không gây mất nước\n'
                    '• Maughan và cộng sự 2016 (AJCN) — so sánh khả năng giữ '
                    'nước giữa nước lọc, trà, cà phê, nước ép và nước thể thao',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      height: 1.55,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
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
      'cà phê, nước ép, sinh tố…), không tính nước có sẵn trong thức ăn. '
      'Con số này là mức gợi ý dựa trên các nghiên cứu về nhu cầu nước.',
      style: TextStyle(
        color: AppColors.textSecondary,
        fontSize: 13.5,
        height: 1.5,
      ),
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
      style: const TextStyle(
        color: _cyanSoft,
        fontSize: 13.5,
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _cyan.withValues(alpha: 0.18)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFFBAE6FD),
          fontSize: 12.5,
          height: 1.55,
          fontFamily: 'monospace',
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
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 6),
            decoration:
                const BoxDecoration(color: _cyan, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      value,
                      style: const TextStyle(
                        color: _cyanSoft,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  note,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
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
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFBBF24).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: const Color(0xFFFBBF24).withValues(alpha: 0.3)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: Color(0xFFFBBF24), size: 18),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Nếu bạn có bệnh thận hoặc tim mạch, con số trong ứng dụng chỉ '
              'là mức nền tham khảo chung — không phải giới hạn điều trị. '
              'Hãy uống theo đúng lượng nước bác sĩ của bạn chỉ định.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
