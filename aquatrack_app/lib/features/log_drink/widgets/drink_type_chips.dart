import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/drink_type.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/ui/ui.dart';

/// Drink type selector using shared Mực nước pills (48 dp targets, cyan fill +
/// dark onCyan text when selected, no glow or gradients).
class DrinkTypeChips extends StatelessWidget {
  final String selectedType;
  final ValueChanged<String> onTypeSelected;

  const DrinkTypeChips({
    super.key,
    required this.selectedType,
    required this.onTypeSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (final drinkType in DrinkType.values)
          AppPillChoice(
            label: drinkType.displayName,
            icon: drinkType.icon,
            selected: selectedType == drinkType.id,
            semanticLabel: drinkType.displayName,
            onTap: () {
              HapticFeedback.selectionClick();
              onTypeSelected(drinkType.id);
            },
          ),
      ],
    );
  }
}
