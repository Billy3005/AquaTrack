import 'package:flutter/material.dart';

import '../data/avatar_catalog.dart';
import '../data/frame_catalog.dart';
import 'aqua_avatar.dart';
import 'avatar_frame.dart';

/// An avatar wearing the frame with [frameId], if any.
///
/// The avatar itself is always [size] wide, with or without a frame. The frame
/// is drawn around it and takes no layout space, so rows never shift.
class FramedAvatar extends StatelessWidget {
  final AquaAvatarSpec spec;
  final String? frameId;
  final double size;

  const FramedAvatar({
    super.key,
    required this.spec,
    required this.frameId,
    this.size = 76,
  });

  @override
  Widget build(BuildContext context) {
    final frame = avatarFrameById(frameId);
    if (frame == null) return AvatarBubble(spec: spec, size: size);

    final footprint = size * AvatarFrame.scale;
    return SizedBox.square(
      dimension: size,
      child: OverflowBox(
        maxWidth: footprint,
        maxHeight: footprint,
        child: AvatarFrame(
          frame: frame,
          size: footprint,
          builder: (bubble) => AvatarBubble(spec: spec, size: bubble),
        ),
      ),
    );
  }
}
