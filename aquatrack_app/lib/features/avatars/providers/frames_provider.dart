import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/app_providers.dart';
import '../../../core/network/api_client.dart';
import '../../auth/presentation/providers/auth_providers.dart';
import '../../profile/providers/profile_provider.dart';
import '../data/frame_catalog.dart';
import '../widgets/avatar_frame.dart';

/// One frame on sale.
class FrameOffer {
  final AvatarFrameStyle frame;
  final int price;
  final bool owned;

  const FrameOffer({
    required this.frame,
    required this.price,
    required this.owned,
  });
}

/// Everything about frames for the signed-in user (`/shop/frames`, ADR 0014).
class FrameShop {
  final List<FrameOffer> offers;
  final AvatarFrameStyle? worn;

  /// Balance when this was loaded. Screens show the profile's, which also
  /// follows coins earned or spent elsewhere.
  final int coins;

  const FrameShop({
    required this.offers,
    required this.worn,
    required this.coins,
  });

  factory FrameShop.fromJson(Map<String, dynamic> json) {
    final offers = <FrameOffer>[];
    for (final item in json['frames'] as List) {
      final data = item as Map;
      final frame = avatarFrameById(data['id'] as String);
      // A frame added on the server later than this app version: skip it.
      if (frame == null) continue;
      offers.add(
        FrameOffer(
          frame: frame,
          price: (data['price'] as num).toInt(),
          owned: data['owned'] == true,
        ),
      );
    }
    return FrameShop(
      offers: offers,
      worn: avatarFrameById(json['equipped'] as String?),
      coins: (json['coins'] as num).toInt(),
    );
  }

  FrameOffer offerFor(AvatarFrameStyle frame) =>
      offers.firstWhere((offer) => offer.frame == frame);
}

final framesProvider =
    AsyncNotifierProvider<FramesNotifier, FrameShop>(FramesNotifier.new);

/// Id of the frame the signed-in user wears; null while unknown or bare.
///
/// Only [AsyncData] counts. While loading, or after an error, Riverpod still
/// carries the previous value, which may belong to the previous account.
final wornFrameIdProvider = Provider<String?>(
  (ref) => switch (ref.watch(framesProvider)) {
    AsyncData(:final value) => value.worn?.id,
    _ => null,
  },
);

class FramesNotifier extends AsyncNotifier<FrameShop> {
  @override
  Future<FrameShop> build() {
    // Load again when someone else signs in.
    ref.watch(authStateProvider.select((auth) => auth.currentUser?.id));
    return _read(ref.watch(apiClientProvider).get('/shop/frames'));
  }

  /// Buys a frame; throws so the caller can say what went wrong.
  Future<FrameShop> buy(AvatarFrameStyle frame) async {
    final shop =
        await _change((api) => api.post('/shop/frames/${frame.id}/purchase'));
    ref.read(profileNotifierProvider.notifier).applyCoinBalance(shop.coins);
    return shop;
  }

  /// Puts an owned frame on, or takes the current one off with null.
  Future<FrameShop> wear(AvatarFrameStyle? frame) => _change(
        (api) =>
            api.put('/shop/frames/equipped', data: {'frame_id': frame?.id}),
      );

  Future<FrameShop> _change(
    Future<ApiResponse<dynamic>> Function(ApiClient api) send,
  ) async {
    final shop = await _read(send(ref.read(apiClientProvider)));
    state = AsyncData(shop);
    return shop;
  }

  static Future<FrameShop> _read(Future<ApiResponse<dynamic>> request) async {
    final response = await request;
    final data = response.data;
    if (response.statusCode != 200 || data is! Map) {
      throw ApiException(response.message, response.statusCode);
    }
    return FrameShop.fromJson(data.cast<String, dynamic>());
  }
}
