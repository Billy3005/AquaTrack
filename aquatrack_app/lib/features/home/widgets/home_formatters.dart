/// Formatting and plain-Vietnamese copy helpers for the Home screen.
class HomeFormatters {
  HomeFormatters._();

  /// Formats millilitres with Vietnamese thousands dots (e.g. `1250` -> `1.250`).
  static String formatMl(int ml) {
    final negative = ml < 0;
    final digits = ml.abs().toString();
    final formatted = digits.replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
    return negative ? '-$formatted' : formatted;
  }

  /// Sensibly rounds a measuring-cup tick value for fraction [fraction] of
  /// [goalMl]. The 100% mark always shows the exact goal; intermediate marks
  /// round to the nearest 50 ml (or 10 ml for very small goals).
  static int measuringCupTickMl(int goalMl, double fraction) {
    if (fraction >= 0.999) return goalMl;
    final raw = goalMl * fraction;
    final step = goalMl >= 1000 ? 50 : 10;
    return (raw / step).round() * step;
  }

  /// Formats a local timestamp as `HH:mm`.
  static String formatTime(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  /// Vietnamese label for a drink type key.
  static String liquidLabel(String type) {
    switch (type) {
      case 'water':
        return 'Nước lọc';
      case 'tea':
        return 'Trà';
      case 'coffee':
        return 'Cà phê';
      case 'juice':
        return 'Nước trái cây';
      case 'milk':
        return 'Sữa';
      case 'soda':
        return 'Nước ngọt';
      case 'sports_drink':
        return 'Nước thể thao';
      case 'smoothie':
        return 'Sinh tố';
      case 'other':
        return 'Khác';
      default:
        return 'Nước lọc';
    }
  }

  /// Vietnamese rank title for a user level.
  static String levelName(int level) {
    if (level >= 50) return 'Thần nước';
    if (level >= 40) return 'Chuyên gia hydration';
    if (level >= 30) return 'Bậc thầy nước';
    if (level >= 20) return 'Ninja hydration';
    if (level >= 10) return 'Chiến binh nước';
    if (level >= 5) return 'Người uống nước';
    return 'Tân binh';
  }

  /// One plain Vietnamese sentence inside the hero vessel describing progress
  /// or what is left today. Never diagnoses dehydration just because it is 0%.
  static String heroStatusSentence({
    required int currentMl,
    required int goalMl,
    required bool isNight,
  }) {
    if (goalMl <= 0) {
      return 'Hãy thiết lập mục tiêu nước hằng ngày.';
    }
    if (currentMl <= 0) {
      return 'Bắt đầu bằng một ly nhé. Hôm nay còn ${formatMl(goalMl)} ml.';
    }
    if (currentMl >= goalMl) {
      final extra = currentMl - goalMl;
      if (extra > 0) {
        return 'Đã đủ mục tiêu, vượt thêm ${formatMl(extra)} ml hôm nay.';
      }
      return 'Bạn đã uống đủ mục tiêu hôm nay.';
    }

    final remaining = goalMl - currentMl;
    final pct = (currentMl / goalMl) * 100;
    if (pct >= 80) {
      return 'Sắp đủ rồi, chỉ còn ${formatMl(remaining)} ml nữa.';
    }
    if (isNight) {
      return 'Còn ${formatMl(remaining)} ml. Nhấp một ngụm nhỏ nếu thấy khát.';
    }
    return 'Hôm nay còn ${formatMl(remaining)} ml nữa.';
  }

  /// Concise, non-repetitive Vietnamese coach line adding new context (time-of-day
  /// pace, hot weather pacing, streak, or an invitation to ask Aqua).
  static String aquaCoachLine({
    required double rawPercent,
    required int streak,
    required int hour,
    required bool isNight,
    required bool isHot,
    double? temperatureC,
  }) {
    if (isHot && temperatureC != null) {
      return 'Trời đang ${temperatureC.round()}°C. Uống đều từng ngụm, đừng đợi thật khát.';
    }
    if (rawPercent >= 100) {
      if (streak > 0) {
        return 'Chuỗi $streak ngày liên tiếp. Hỏi Aqua cách giữ nhịp đều cho ngày mai.';
      }
      return 'Nhịp hôm nay rất ổn. Hỏi Aqua về thói quen uống nước của bạn.';
    }
    if (isNight) {
      return 'Muộn rồi, uống lượng vừa phải để không ảnh hưởng giấc ngủ.';
    }
    if (hour >= 6 && hour < 12) {
      if (rawPercent < 25) {
        return 'Buổi sáng dễ quên uống nước. Một ly sớm giúp cơ thể tỉnh táo hơn.';
      }
      return 'Nhịp buổi sáng đang tốt. Chia nhỏ từng ngụm đều cho tới trưa nhé.';
    }
    if (hour >= 12 && hour < 18) {
      if (rawPercent < 50) {
        return 'Đã qua trưa, nhịp hôm nay hơi chậm. Nhấp đều mỗi tiếng một lần nhé.';
      }
      if (streak > 0) {
        return 'Đang giữ chuỗi $streak ngày. Hỏi Aqua nếu muốn đặt nhắc buổi chiều.';
      }
      return 'Nhịp buổi chiều khá ổn. Hỏi Aqua về thói quen uống nước của bạn.';
    }
    if (streak > 0) {
      return 'Chuỗi $streak ngày đang nối tiếp. Uống rải đều trước tối muộn nhé.';
    }
    return 'Hỏi Aqua về thói quen uống nước của bạn.';
  }
}
