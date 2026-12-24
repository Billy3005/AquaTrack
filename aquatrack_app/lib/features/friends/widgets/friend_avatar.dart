import 'package:flutter/material.dart';

import '../../avatars/data/avatar_catalog.dart';
import '../../avatars/widgets/framed_avatar.dart';

/// Someone's avatar and worn frame, from the ids the friends API sends.
///
/// Unknown or missing ids show the default avatar, or no frame.
class FriendAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String? frameId;
  final double size;

  const FriendAvatar({
    super.key,
    required this.avatarUrl,
    this.frameId,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    const prefix = '/avatars/';
    final url = avatarUrl;
    final id = url != null && url.startsWith(prefix)
        ? url.substring(prefix.length)
        : null;
    return FramedAvatar(
      spec: avatarSpecOrDefault(id),
      frameId: frameId,
      size: size,
    );
  }
}
