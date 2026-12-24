import '../widgets/avatar_frame.dart';

/// Names for the frames the server sells. Ids are the enum names and must match
/// `avatar_frame_service.py`; prices come from the server.
extension AvatarFrameInfo on AvatarFrameStyle {
  String get id => name;

  String get displayName => switch (this) {
        AvatarFrameStyle.ripple => 'Gợn sóng',
        AvatarFrameStyle.bubbles => 'Bọt biển',
        AvatarFrameStyle.lotus => 'Hồ sen',
        AvatarFrameStyle.coral => 'San hô',
        AvatarFrameStyle.ice => 'Băng tuyết',
        AvatarFrameStyle.koi => 'Cá koi',
      };
}

/// The frame for a server id, or null when there is none or this version of the
/// app does not have the drawing yet.
AvatarFrameStyle? avatarFrameById(String? id) =>
    id == null ? null : AvatarFrameStyle.values.asNameMap()[id];
