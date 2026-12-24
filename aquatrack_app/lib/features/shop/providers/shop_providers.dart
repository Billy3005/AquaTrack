import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/app_providers.dart';
import '../../../core/network/api_client.dart';

/// Whether the user currently owns a Streak Freeze, plus its Coin price.
/// Mirrors `GET /shop/streak-freeze` (ADR 0004).
class StreakFreezeStatus {
  final bool owned;
  final int price;

  const StreakFreezeStatus({required this.owned, required this.price});

  factory StreakFreezeStatus.fromJson(Map<String, dynamic> json) {
    final rawPrice = json['price'];
    if (rawPrice is! num || rawPrice.toInt() <= 0) {
      throw const ApiException('Dữ liệu vật phẩm không hợp lệ', 500);
    }
    return StreakFreezeStatus(
      owned: json['owned'] == true,
      price: rawPrice.toInt(),
    );
  }
}

/// Fetches the user's Streak Freeze ownership/price. Throws on non-200 or
/// malformed responses so the UI shows an explicit retry state instead of
/// inventing `owned: false, price: 300`.
final streakFreezeStatusProvider =
    FutureProvider.autoDispose<StreakFreezeStatus>((ref) async {
  final api = ref.watch(apiClientProvider);
  final res = await api.get('/shop/streak-freeze');
  final data = res.data;
  if (res.statusCode == 200 && data is Map) {
    return StreakFreezeStatus.fromJson(data.cast<String, dynamic>());
  }
  throw ApiException(
    res.message.isNotEmpty ? res.message : 'Không tải được trạng thái vật phẩm',
    res.statusCode,
  );
});
