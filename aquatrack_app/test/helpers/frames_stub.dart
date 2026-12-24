import 'package:aquatrack_app/features/avatars/providers/frames_provider.dart';
import 'package:aquatrack_app/features/avatars/widgets/avatar_frame.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class _StubFrames extends FramesNotifier {
  final AvatarFrameStyle? worn;
  _StubFrames(this.worn);

  @override
  Future<FrameShop> build() async {
    const prices = {
      AvatarFrameStyle.ripple: 80,
      AvatarFrameStyle.bubbles: 120,
      AvatarFrameStyle.lotus: 180,
      AvatarFrameStyle.coral: 220,
      AvatarFrameStyle.ice: 260,
      AvatarFrameStyle.koi: 400,
    };
    return FrameShop(
      offers: [
        for (final MapEntry(:key, :value) in prices.entries)
          FrameOffer(frame: key, price: value, owned: key == worn),
      ],
      worn: worn,
      coins: 0,
    );
  }
}

/// Avatar frames without a server, for screens that show the user's avatar.
Override framesOverride({AvatarFrameStyle? worn}) =>
    framesProvider.overrideWith(() => _StubFrames(worn));
