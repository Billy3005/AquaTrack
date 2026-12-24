import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/app_bottom_sheet.dart';
import '../../../shared/widgets/ui/app_button.dart';
import '../../../shared/widgets/ui/app_pill_choice.dart';
import '../../../shared/widgets/ui/app_surface.dart';
import '../data/reminder_slot.dart';
import '../logic/schedule_suggestion.dart';
import '../providers/reminder_provider.dart';

String _fmt(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// Pick a time using a dark-themed Material time picker matching Wafubi tokens.
Future<TimeOfDay?> _pickTime(BuildContext context, TimeOfDay initial) {
  return showTimePicker(
    context: context,
    initialTime: initial,
    builder: (context, child) => Theme(
      data: Theme.of(context).copyWith(
        colorScheme: const ColorScheme.dark(
          primary: AppColors.cyan,
          onPrimary: AppColors.onCyan,
          surface: AppColors.surface,
          onSurface: AppColors.textPrimary,
        ),
      ),
      child: child!,
    ),
  );
}

/// Add (`existing == null`) or edit a single Reminder Slot.
Future<void> showSlotEditSheet(
  BuildContext context,
  WidgetRef ref, {
  ReminderSlot? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => SlotEditSheet(existing: existing),
  );
}

/// Generate a fresh schedule from a waking window.
Future<void> showSuggestionSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const SuggestionSheet(),
  );
}

class _PermissionOffBanner extends StatefulWidget {
  const _PermissionOffBanner();

  @override
  State<_PermissionOffBanner> createState() => _PermissionOffBannerState();
}

class _PermissionOffBannerState extends State<_PermissionOffBanner> {
  bool _requesting = false;

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final state = ref.watch(reminderProvider);
        if (state.loading || state.permissionGranted) {
          return const SizedBox.shrink();
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: AppSurface(
            padding: const EdgeInsets.all(AppSpacing.md),
            borderColor: AppColors.streakOrange.withValues(alpha: 0.55),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.notifications_off_outlined,
                      color: AppColors.streakOrange,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Quyền thông báo đang tắt. Điện thoại sẽ không phát nhắc nhở cho đến khi bạn bật.',
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                AppButton.primary(
                  label: 'Bật thông báo',
                  isLoading: _requesting,
                  expand: true,
                  onPressed: _requesting
                      ? null
                      : () async {
                          setState(() => _requesting = true);
                          try {
                            await ref
                                .read(reminderProvider.notifier)
                                .ensurePermission();
                          } finally {
                            if (mounted) {
                              setState(() => _requesting = false);
                            }
                          }
                        },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Bottom sheet content for adding or editing a single reminder slot.
class SlotEditSheet extends ConsumerStatefulWidget {
  final ReminderSlot? existing;

  const SlotEditSheet({super.key, this.existing});

  @override
  ConsumerState<SlotEditSheet> createState() => _SlotEditSheetState();
}

class _SlotEditSheetState extends ConsumerState<SlotEditSheet> {
  late int _hour;
  late int _minute;
  late ReminderTone _tone;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _hour = e?.hour ?? 9;
    _minute = e?.minute ?? 0;
    _tone = e?.tone ?? ReminderTone.friendly;
  }

  Future<void> _handleSave() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      final notifier = ref.read(reminderProvider.notifier);
      if (widget.existing != null) {
        await notifier.updateSlot(
          widget.existing!.id,
          hour: _hour,
          minute: _minute,
          tone: _tone,
        );
      } else {
        await notifier.addSlot(
          hour: _hour,
          minute: _minute,
          tone: _tone,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _handleDelete() async {
    if (_submitting || widget.existing == null) return;
    setState(() => _submitting = true);
    try {
      await ref.read(reminderProvider.notifier).removeSlot(widget.existing!.id);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final timeStr = _fmt(_hour, _minute);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AppBottomSheetScaffold(
        title: isEdit ? 'Sửa mốc nhắc' : 'Thêm mốc nhắc',
        subtitle: 'Nhắc lặp lại hằng ngày vào khung giờ bạn chọn.',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _PermissionOffBanner(),
            Semantics(
              button: true,
              label:
                  'Giờ nhắc $timeStr, ${timeOfDayLabel(_hour)}. Chạm để đổi giờ',
              excludeSemantics: true,
              child: Material(
                color: AppColors.background,
                borderRadius: AppRadius.surfaceAll,
                child: InkWell(
                  borderRadius: AppRadius.surfaceAll,
                  onTap: _submitting
                      ? null
                      : () async {
                          final picked = await _pickTime(
                            context,
                            TimeOfDay(hour: _hour, minute: _minute),
                          );
                          if (picked != null && mounted) {
                            setState(() {
                              _hour = picked.hour;
                              _minute = picked.minute;
                            });
                          }
                        },
                  child: Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(
                      minHeight: AppSpacing.minTouchTarget,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.md,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: AppRadius.surfaceAll,
                      border: Border.all(
                        color: AppColors.cyan.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          timeStr,
                          style: AppTextStyles.displayMedium.copyWith(
                            color: AppColors.cyanLight,
                            fontFeatures: AppTextStyles.tabularFigures,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Chạm để đổi giờ (${timeOfDayLabel(_hour)})',
                          style: AppTextStyles.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const Text('Giọng nhắc', style: AppTextStyles.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: ReminderTone.values.map((tone) {
                return AppPillChoice(
                  label: tone.label,
                  selected: tone == _tone,
                  enabled: !_submitting,
                  onTap: () => setState(() => _tone = tone),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.xl),
            AppButton.primary(
              label: isEdit ? 'Lưu thay đổi' : 'Thêm mốc nhắc',
              isLoading: _submitting,
              expand: true,
              onPressed: _submitting ? null : _handleSave,
            ),
            if (isEdit) ...[
              const SizedBox(height: AppSpacing.xs),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSpacing.minTouchTarget,
                  ),
                  child: TextButton(
                    onPressed: _submitting ? null : _handleDelete,
                    child: Text(
                      'Xóa mốc này',
                      style: AppTextStyles.labelLarge.copyWith(
                        color: AppColors.error,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet content for generating a full schedule from waking hours.
class SuggestionSheet extends ConsumerStatefulWidget {
  const SuggestionSheet({super.key});

  @override
  ConsumerState<SuggestionSheet> createState() => _SuggestionSheetState();
}

class _SuggestionSheetState extends ConsumerState<SuggestionSheet> {
  late int _wake;
  late int _sleep;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final state = ref.read(reminderProvider);
    _wake = state.wakeMinutes;
    _sleep = state.sleepMinutes;
  }

  List<int> get _preview => suggestReminderTimes(
        wakeMinutes: _wake,
        sleepMinutes: _sleep,
      );

  Future<void> _pickWindow({required bool isWake}) async {
    if (_submitting) return;
    final current = isWake ? _wake : _sleep;
    final picked = await _pickTime(
      context,
      TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked != null && mounted) {
      setState(() {
        final m = picked.hour * 60 + picked.minute;
        if (isWake) {
          _wake = m;
        } else {
          _sleep = m;
        }
      });
    }
  }

  Future<void> _handleApply() async {
    if (_submitting || _preview.isEmpty) return;
    final hasExisting = ref.read(reminderProvider).slots.isNotEmpty;
    setState(() => _submitting = true);
    try {
      if (hasExisting) {
        final ok = await _confirmReplace(context);
        if (ok != true || !mounted) return;
      }
      await ref.read(reminderProvider.notifier).applySuggestion(
            wakeMinutes: _wake,
            sleepMinutes: _sleep,
          );
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<bool?> _confirmReplace(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.surfaceAll,
        ),
        title: const Text(
          'Thay lịch hiện tại?',
          style: AppTextStyles.headlineSmall,
        ),
        content: const Text(
          'Lịch gợi ý mới sẽ thay thế toàn bộ các mốc nhắc bạn đang có.',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Thay lịch'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final valid = preview.isNotEmpty;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AppBottomSheetScaffold(
        title: 'Gợi ý lịch nhắc',
        subtitle:
            'Chọn giờ thức dậy và đi ngủ để chia đều các mốc nhắc cách nhau khoảng 2 tiếng.',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _PermissionOffBanner(),
            Row(
              children: [
                Expanded(
                  child: _WindowField(
                    caption: 'Thức dậy',
                    time: _fmt(_wake ~/ 60, _wake % 60),
                    enabled: !_submitting,
                    onTap: () => _pickWindow(isWake: true),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _WindowField(
                    caption: 'Đi ngủ',
                    time: _fmt(_sleep ~/ 60, _sleep % 60),
                    enabled: !_submitting,
                    onTap: () => _pickWindow(isWake: false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              valid
                  ? 'Sẽ tạo ${preview.length} mốc nhắc trong ngày:'
                  : 'Giờ đi ngủ phải sau giờ thức dậy.',
              style: AppTextStyles.titleSmall.copyWith(
                color: valid ? AppColors.textPrimary : AppColors.error,
              ),
            ),
            if (valid) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: preview
                    .map(
                      (m) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: AppRadius.pill,
                          border: Border.all(
                            color: AppColors.cyan.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          _fmt(m ~/ 60, m % 60),
                          style: AppTextStyles.labelLarge.copyWith(
                            color: AppColors.cyanLight,
                            fontFeatures: AppTextStyles.tabularFigures,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            AppButton.primary(
              label: 'Áp dụng lịch nhắc',
              isLoading: _submitting,
              expand: true,
              onPressed: (!valid || _submitting) ? null : _handleApply,
            ),
          ],
        ),
      ),
    );
  }
}

class _WindowField extends StatelessWidget {
  final String caption;
  final String time;
  final bool enabled;
  final VoidCallback onTap;

  const _WindowField({
    required this.caption,
    required this.time,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: '$caption $time. Chạm để đổi giờ',
      excludeSemantics: true,
      child: Material(
        color: AppColors.background,
        borderRadius: AppRadius.surfaceAll,
        child: InkWell(
          borderRadius: AppRadius.surfaceAll,
          onTap: enabled ? onTap : null,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTouchTarget,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              borderRadius: AppRadius.surfaceAll,
              border: Border.all(color: AppColors.borderColor),
            ),
            child: Column(
              children: [
                Text(
                  caption,
                  style: AppTextStyles.labelMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  time,
                  style: AppTextStyles.headlineMedium.copyWith(
                    color: AppColors.textPrimary,
                    fontFeatures: AppTextStyles.tabularFigures,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
