import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/ui.dart';

/// Confirmation for permanent account deletion.
///
/// Requires typing XOÁ rather than tapping a red button so an accidental tap
/// cannot erase the user's account and history.
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key});

  @override
  State<DeleteAccountDialog> createState() => DeleteAccountDialogState();
}

class DeleteAccountDialogState extends State<DeleteAccountDialog> {
  static const _phrase = 'XOÁ';

  final _controller = TextEditingController();
  bool _matches = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final matches = _controller.text.trim().toUpperCase() == _phrase;
      if (matches != _matches) setState(() => _matches = matches);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadius.surfaceAll,
        side: BorderSide(color: AppColors.borderColor),
      ),
      title: const Text(
        'Xóa tài khoản vĩnh viễn?',
        style: AppTextStyles.headlineSmall,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Toàn bộ dữ liệu sẽ bị xóa khỏi máy chủ và không thể khôi phục:\n\n'
              '- Lịch sử uống nước và thống kê\n'
              '- Cấp độ, XP, thành tựu và ảnh đại diện đã mở\n'
              '- Bạn bè, thử thách và lịch sử trò chuyện\n\n'
              'Đây không phải tạm khoá, không có cách nào lấy lại tài khoản này.',
              style: AppTextStyles.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            const Text(
              'Nhập $_phrase để xác nhận',
              style: AppTextStyles.labelLarge,
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              style: AppTextStyles.inputText,
              decoration: const InputDecoration(
                hintText: _phrase,
                focusedBorder: OutlineInputBorder(
                  borderRadius: AppRadius.surfaceAll,
                  borderSide: BorderSide(color: AppColors.error, width: 1.5),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        AppButton.text(
          label: 'Giữ tài khoản',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        TextButton(
          onPressed: _matches ? () => Navigator.of(context).pop(true) : null,
          style: TextButton.styleFrom(
            minimumSize: const Size(
              AppSpacing.minTouchTarget,
              AppSpacing.minTouchTarget,
            ),
            foregroundColor: AppColors.error,
            disabledForegroundColor: AppColors.disabled,
          ),
          child: const Text(
            'Xoá vĩnh viễn',
            style: AppTextStyles.labelLarge,
          ),
        ),
      ],
    );
  }
}
