import 'package:flutter/material.dart';

import '../hydration/drink_volume.dart';

/// Drink type with hydration coefficient and UI properties.
/// Regular tea and coffee match water (Killer et al. 2014, PLoS ONE; Maughan
/// et al. 2016, AJCN); juice (0.90) and smoothie (0.85) approximate water
/// content.
enum DrinkType {
  water('water', 'Nước lọc', Icons.water_drop, 1.0),
  tea('tea', 'Trà', Icons.emoji_food_beverage, 1.0),
  coffee('coffee', 'Cà phê', Icons.local_cafe, 1.0),
  juice('juice', 'Nước ép', Icons.local_drink, 0.9),
  smoothie('smoothie', 'Sinh tố', Icons.blender, 0.85);

  const DrinkType(this.id, this.displayName, this.icon, this.hydrationCoeff);

  final String id;
  final String displayName;
  final IconData icon;
  final double hydrationCoeff;

  /// Get DrinkType from id
  static DrinkType fromId(String id) {
    return values.firstWhere(
      (type) => type.id == id,
      orElse: () => DrinkType.water,
    );
  }

  /// Calculate effective amount with hydration coefficient (matches backend
  /// truncation `int(volume * factor)`).
  int getEffectiveAmount(int originalAmount) {
    return calculateEffectiveVolumeMl(originalAmount, id);
  }
}
