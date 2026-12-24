import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/hydration/drink_volume.dart';
import '../../../core/models/drink_type.dart';
import '../../../core/models/vision_result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../../home/widgets/home_formatters.dart';

/// Bottom-anchored Smart Scan result panel ("Mực nước").
///
/// Shows the detected drink type (editable, because the guess can be wrong),
/// physical volume with stepper + direct numeric entry (50..5000 ml), a plain
/// effective-water line only when it differs (juice/smoothie), a calm notice
/// when confidence < 60% (no bare percentage, no "AI ·"), and two clear
/// actions: "Chụp lại" and "Ghi X ml" (no fake "+20 XP" promise).
class ScanResultPanel extends StatefulWidget {
  final VisionResult result;
  final bool isLogging;
  final VoidCallback onRescan;
  final void Function(int volumeMl, String liquidType) onLog;

  const ScanResultPanel({
    super.key,
    required this.result,
    required this.isLogging,
    required this.onRescan,
    required this.onLog,
  });

  @override
  State<ScanResultPanel> createState() => _ScanResultPanelState();
}

class _ScanResultPanelState extends State<ScanResultPanel> {
  static const int _step = 50;
  static const double _lowConfidenceThreshold = 0.60;

  late int _ml;
  late String _liquidType;

  @override
  void initState() {
    super.initState();
    _ml = widget.result.estimatedVolumeMl
        .clamp(kMinDrinkVolumeMl, kMaxDrinkVolumeMl);
    _liquidType = DrinkType.fromId(widget.result.liquidType).id;
  }

  @override
  void didUpdateWidget(ScanResultPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.result != widget.result) {
      _ml = widget.result.estimatedVolumeMl
          .clamp(kMinDrinkVolumeMl, kMaxDrinkVolumeMl);
      _liquidType = DrinkType.fromId(widget.result.liquidType).id;
    }
  }

  int get _effectiveMl => calculateEffectiveVolumeMl(_ml, _liquidType);

  bool get _isLowConfidence =>
      widget.result.confidence < _lowConfidenceThreshold;

  DrinkType get _selectedDrink => DrinkType.fromId(_liquidType);

  void _bump(int delta) {
    HapticFeedback.lightImpact();
    setState(() {
      _ml = (_ml + delta).clamp(kMinDrinkVolumeMl, kMaxDrinkVolumeMl);
    });
  }

  void _openAmountEditor() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.overlay,
      builder: (_) => _ScanAmountEditorSheet(
        initialMl: _ml,
        onConfirm: (value) => setState(() => _ml = value),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final formattedMl = HomeFormatters.formatMl(_ml);
    final formattedEffective = HomeFormatters.formatMl(_effectiveMl);
    final showEffectiveLine = _effectiveMl != _ml;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.sheetTop,
        border: Border(
          top: BorderSide(color: AppColors.borderColor, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: ExcludeSemantics(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: const BoxDecoration(
                      color: AppColors.disabled,
                      borderRadius: AppRadius.pill,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // Header: drink name + container hint (if provided)
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: AppColors.surfaceLight,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _selectedDrink.icon,
                      color: AppColors.cyanLight,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _selectedDrink.displayName,
                          style: AppTextStyles.headlineSmall,
                          softWrap: true,
                        ),
                        if (widget.result.containerLabel.trim().isNotEmpty)
                          Text(
                            widget.result.containerLabel,
                            style: AppTextStyles.labelSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                ],
              ),

              if (_isLowConfidence) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceLight,
                    borderRadius: AppRadius.surfaceAll,
                    border: Border.all(
                      color: AppColors.warning.withValues(alpha: 0.45),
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
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          'Chưa chắc lắm, bạn xem lại lượng nước nhé',
                          style: AppTextStyles.labelMedium.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: AppSpacing.md),

              // Amount editor: [-] tappable amount [+]
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: AppRadius.surfaceAll,
                  border: Border.all(color: AppColors.borderColor),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _ScanStepButton(
                      icon: Icons.remove_rounded,
                      semanticLabel: 'Giảm $_step mililit',
                      enabled: !widget.isLogging && _ml > kMinDrinkVolumeMl,
                      onTap: () => _bump(-_step),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: '$_ml mililit. Chạm để sửa số.',
                        child: InkWell(
                          onTap: widget.isLogging ? null : _openAmountEditor,
                          borderRadius: AppRadius.surfaceAll,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: AppSpacing.minTouchTarget,
                            ),
                            child: ExcludeSemantics(
                              child: Center(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '$formattedMl ml',
                                          maxLines: 1,
                                          style: AppTextStyles.displaySmall,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xxs),
                                    const Icon(
                                      Icons.edit_outlined,
                                      size: 16,
                                      color: AppColors.textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    _ScanStepButton(
                      icon: Icons.add_rounded,
                      semanticLabel: 'Tăng $_step mililit',
                      enabled: !widget.isLogging && _ml < kMaxDrinkVolumeMl,
                      onTap: () => _bump(_step),
                    ),
                  ],
                ),
              ),

              if (showEffectiveLine) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Tính là $formattedEffective ml nước',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.cyanLight,
                  ),
                ),
              ],

              const SizedBox(height: AppSpacing.md),

              // Editable drink type pills
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final type in DrinkType.values)
                    AppPillChoice(
                      label: type.displayName,
                      selected: _liquidType == type.id,
                      onTap: widget.isLogging
                          ? () {}
                          : () {
                              HapticFeedback.selectionClick();
                              setState(() => _liquidType = type.id);
                            },
                    ),
                ],
              ),

              const SizedBox(height: AppSpacing.md),

              // Actions: Chụp lại + Ghi X ml
              Row(
                children: [
                  AppButton.secondary(
                    label: 'Chụp lại',
                    onPressed: widget.isLogging ? null : widget.onRescan,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppButton.primary(
                      label: 'Ghi $formattedMl ml',
                      expand: true,
                      isLoading: widget.isLogging,
                      onPressed: widget.isLogging
                          ? null
                          : () => widget.onLog(_ml, _liquidType),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScanStepButton extends StatelessWidget {
  final IconData icon;
  final String semanticLabel;
  final bool enabled;
  final VoidCallback onTap;

  const _ScanStepButton({
    required this.icon,
    required this.semanticLabel,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: Material(
        color: enabled ? AppColors.surfaceLight : AppColors.surface,
        shape: CircleBorder(
          side: BorderSide(
            color: enabled ? AppColors.borderColor : AppColors.disabled,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: AppSpacing.minTouchTarget,
            height: AppSpacing.minTouchTarget,
            child: Icon(
              icon,
              size: 22,
              color: enabled ? AppColors.textPrimary : AppColors.disabled,
            ),
          ),
        ),
      ),
    );
  }
}

class _ScanAmountEditorSheet extends StatefulWidget {
  final int initialMl;
  final ValueChanged<int> onConfirm;

  const _ScanAmountEditorSheet({
    required this.initialMl,
    required this.onConfirm,
  });

  @override
  State<_ScanAmountEditorSheet> createState() => _ScanAmountEditorSheetState();
}

class _ScanAmountEditorSheetState extends State<_ScanAmountEditorSheet> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.initialMl}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null ||
        parsed < kMinDrinkVolumeMl ||
        parsed > kMaxDrinkVolumeMl) {
      setState(() {
        _error =
            'Nhập số từ $kMinDrinkVolumeMl đến ${HomeFormatters.formatMl(kMaxDrinkVolumeMl)} ml.';
      });
      return;
    }
    widget.onConfirm(parsed);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: AppBottomSheetScaffold(
        title: 'Sửa lượng nước',
        subtitle:
            'Từ $kMinDrinkVolumeMl đến ${HomeFormatters.formatMl(kMaxDrinkVolumeMl)} ml.',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: AppTextStyles.headlineSmall.copyWith(
                fontFeatures: AppTextStyles.tabularFigures,
              ),
              decoration: InputDecoration(
                suffixText: 'ml',
                suffixStyle: AppTextStyles.bodyMedium,
                errorText: _error,
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.md),
            AppButton.primary(
              label: 'Xong',
              expand: true,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
