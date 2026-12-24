import 'dart:io';

import '../../../core/network/api_client.dart';
import '../models/friend_model.dart';
import '../models/notification_models.dart';
import '../models/social_failure.dart';
import '../models/suggested_friend.dart';

/// The current user's invite code and how many people they've referred
/// (ADR-0007). `validatedCount` counts referrals that have started using the app.
class ReferralInfo {
  final String code;
  final int invitedCount;
  final int validatedCount;

  const ReferralInfo({
    required this.code,
    required this.invitedCount,
    required this.validatedCount,
  });

  factory ReferralInfo.fromJson(Map<String, dynamic> json) => ReferralInfo(
        code: json['code'] as String? ?? '',
        invitedCount: json['invited_count'] as int? ?? 0,
        validatedCount: json['validated_count'] as int? ?? 0,
      );
}

/// Social service for friend management and social features
class SocialService {
  final ApiClient _apiService;

  SocialService(this._apiService);

  /// Get the current user's referral code + invite counts (ADR-0007).
  Future<ReferralInfo> getReferral() async {
    try {
      final response = await _apiService.get<Map<String, dynamic>>(
        '/friends/referral',
      );

      if (response.isSuccess && response.data != null) {
        return ReferralInfo.fromJson(response.data!);
      }

      throw SocialFailure.server(
        message: 'Failed to load referral code',
        statusCode: response.statusCode,
      );
    } on ApiException catch (e) {
      throw SocialFailure.fromApiException(e);
    } on SocketException {
      throw const SocialFailure.network(message: 'Network connection failed');
    } catch (e) {
      throw SocialFailure.unknown(
        message: 'Unexpected error loading referral code',
        originalException: e is Exception ? e : Exception(e.toString()),
      );
    }
  }

  /// Get user's friends list
  Future<List<Friend>> getFriends() async {
    try {
      final response = await _apiService.get<Map<String, dynamic>>('/friends/');

      if (response.isSuccess && response.data != null) {
        final List<dynamic> friendsData = response.data!['friends'] ?? [];
        return friendsData.map((json) => Friend.fromJson(json)).toList();
      }

      throw SocialFailure.server(
        message: 'Failed to load friends',
        statusCode: response.statusCode,
      );
    } on ApiException catch (e) {
      throw SocialFailure.fromApiException(e);
    } on SocketException {
      throw const SocialFailure.network(message: 'Network connection failed');
    } catch (e) {
      throw SocialFailure.unknown(
        message: 'Unexpected error loading friends',
        originalException: e is Exception ? e : Exception(e.toString()),
      );
    }
  }

  /// Get pending friend requests
  Future<List<FriendRequest>> getPendingRequests() async {
    try {
      final response = await _apiService.get<Map<String, dynamic>>(
        '/friends/requests/',
      );

      if (response.isSuccess && response.data != null) {
        final List<dynamic> requestsData = response.data!['requests'] ?? [];
        return requestsData
            .map((json) => FriendRequest.fromJson(json))
            .toList();
      }

      throw Exception('Failed to load friend requests: ${response.statusCode}');
    } on ApiException catch (e) {
      throw Exception('API error loading requests: ${e.message}');
    } catch (e) {
      throw Exception('Error loading friend requests: $e');
    }
  }

  /// Get weekly leaderboard
  Future<List<WeeklyLeaderboardEntry>> getWeeklyLeaderboard() async {
    try {
      final response = await _apiService.get<Map<String, dynamic>>(
        '/friends/leaderboard/weekly/',
      );

      if (response.isSuccess && response.data != null) {
        final List<dynamic> leaderboardData =
            response.data!['leaderboard'] ?? [];
        return leaderboardData
            .map((json) => WeeklyLeaderboardEntry.fromJson(json))
            .toList();
      }

      throw Exception('Failed to load leaderboard: ${response.statusCode}');
    } on ApiException catch (e) {
      throw Exception('API error loading leaderboard: ${e.message}');
    } catch (e) {
      throw Exception('Error loading leaderboard: $e');
    }
  }

  /// Get the interaction ranking ("BẠN TÔI ƠI") — friends ranked by how much
  /// they interact with the current user (incoming reminders + gifts).
  Future<List<InteractionEntry>> getInteractionLeaderboard() async {
    try {
      final response = await _apiService.get<Map<String, dynamic>>(
        '/friends/leaderboard/interactions/',
      );

      if (response.isSuccess && response.data != null) {
        final List<dynamic> data = response.data!['interactions'] ?? [];
        return data
            .map((json) =>
                InteractionEntry.fromJson(json as Map<String, dynamic>))
            .toList();
      }

      throw Exception(
        'Failed to load interaction ranking: ${response.statusCode}',
      );
    } on ApiException catch (e) {
      throw Exception('API error loading interaction ranking: ${e.message}');
    } catch (e) {
      throw Exception('Error loading interaction ranking: $e');
    }
  }

  /// Get social statistics
  Future<SocialStats> getSocialStats() async {
    try {
      final response = await _apiService.get<Map<String, dynamic>>(
        '/friends/stats/',
      );

      if (response.isSuccess && response.data != null) {
        return SocialStats.fromJson(response.data!);
      }

      throw Exception('Failed to load social stats: ${response.statusCode}');
    } on ApiException catch (e) {
      throw Exception('API error loading stats: ${e.message}');
    } catch (e) {
      throw Exception('Error loading social stats: $e');
    }
  }

  /// Send a friend request. Goes by account id: usernames are not unique.
  Future<bool> sendFriendRequest(String userId, String? message) async {
    try {
      final response = await _apiService.post<Map<String, dynamic>>(
        '/friends/request/',
        data: {'user_id': userId, if (message != null) 'message': message},
      );

      return response.isSuccess;
    } on ApiException catch (e) {
      throw SocialFailure.fromApiException(e);
    } on SocketException {
      throw const SocialFailure.network(message: 'Network connection failed');
    } catch (e) {
      throw SocialFailure.unknown(
        message: 'Unexpected error sending friend request',
        originalException: e is Exception ? e : Exception(e.toString()),
      );
    }
  }

  /// Respond to friend request (accept/decline)
  Future<bool> respondToFriendRequest(
    String requestId, {
    required bool accept,
  }) async {
    try {
      final response = await _apiService.put<Map<String, dynamic>>(
        '/friends/request/$requestId/',
        data: {'action': accept ? 'accept' : 'decline'},
      );

      return response.isSuccess;
    } on ApiException catch (e) {
      throw Exception('API error responding to request: ${e.message}');
    } catch (e) {
      throw Exception('Error responding to friend request: $e');
    }
  }

  /// Remove friend
  Future<bool> removeFriend(String friendId) async {
    try {
      final response = await _apiService.delete<Map<String, dynamic>>(
        '/friends/$friendId/',
      );

      return response.isSuccess;
    } on ApiException catch (e) {
      throw Exception('API error removing friend: ${e.message}');
    } catch (e) {
      throw Exception('Error removing friend: $e');
    }
  }

  /// Send hydration reminder to friend. Throws [SocialFailure] on failure so
  /// the caller can surface the backend message (e.g. the 30-min cooldown).
  Future<bool> sendHydrationReminder(String friendId) async {
    try {
      final response = await _apiService.post<Map<String, dynamic>>(
        '/friends/$friendId/remind/',
        data: {'type': 'hydration', 'message': 'Đã đến lúc uống nước rồi! 💧'},
      );

      return response.isSuccess;
    } on ApiException catch (e) {
      throw SocialFailure.fromApiException(e);
    } on SocketException {
      throw const SocialFailure.network(message: 'Network connection failed');
    } catch (e) {
      throw SocialFailure.unknown(
        message: 'Unexpected error sending reminder',
        originalException: e is Exception ? e : Exception(e.toString()),
      );
    }
  }

  /// Search users by username
  Future<List<Friend>> searchUsers(String query) async {
    try {
      final response = await _apiService.get<List<dynamic>>(
        '/friends/search/',
        queryParams: {'q': query},
      );

      if (response.isSuccess && response.data != null) {
        return response.data!
            .map((json) => Friend.fromJson(json as Map<String, dynamic>))
            .toList();
      }

      throw SocialFailure.server(
        message: 'Failed to search users',
        statusCode: response.statusCode,
      );
    } on ApiException catch (e) {
      throw SocialFailure.fromApiException(e);
    } on SocketException {
      throw const SocialFailure.network(message: 'Network connection failed');
    } catch (e) {
      throw SocialFailure.unknown(
        message: 'Unexpected error searching users',
        originalException: e is Exception ? e : Exception(e.toString()),
      );
    }
  }

  /// People you may know — friends-of-friends ranked by mutual count.
  Future<List<SuggestedFriend>> getSuggestedFriends() async {
    try {
      final response = await _apiService.get<List<dynamic>>(
        '/friends/suggestions/',
      );

      if (response.isSuccess && response.data != null) {
        return response.data!
            .map((json) =>
                SuggestedFriend.fromJson(json as Map<String, dynamic>))
            .toList();
      }

      throw SocialFailure.server(
        message: 'Failed to load suggestions',
        statusCode: response.statusCode,
      );
    } on ApiException catch (e) {
      throw SocialFailure.fromApiException(e);
    } on SocketException {
      throw const SocialFailure.network(message: 'Network connection failed');
    } catch (e) {
      throw SocialFailure.unknown(
        message: 'Unexpected error loading suggestions',
        originalException: e is Exception ? e : Exception(e.toString()),
      );
    }
  }

  /// Get friend profile
  Future<Friend> getFriendProfile(String friendId) async {
    try {
      final response = await _apiService.get<Map<String, dynamic>>(
        '/friends/$friendId/',
      );

      if (response.isSuccess && response.data != null) {
        return Friend.fromJson(response.data!);
      }

      throw Exception('Failed to load friend profile: ${response.statusCode}');
    } on ApiException catch (e) {
      throw Exception('API error loading profile: ${e.message}');
    } catch (e) {
      throw Exception('Error loading friend profile: $e');
    }
  }

  /// Update friend status (for current user)
  Future<bool> updateStatus(FriendStatus status) async {
    try {
      final response = await _apiService.put<Map<String, dynamic>>(
        '/friends/me/status/',
        data: {'status': status.value},
      );

      return response.isSuccess;
    } on ApiException catch (e) {
      throw Exception('API error updating status: ${e.message}');
    } catch (e) {
      throw Exception('Error updating status: $e');
    }
  }

  /// Get notifications inbox (reminders received + challenge invites/results)
  Future<List<AppNotification>> getNotifications() async {
    try {
      final response = await _apiService.get<Map<String, dynamic>>(
        '/friends/notifications/',
      );

      if (response.isSuccess && response.data != null) {
        final List<dynamic> data = response.data!['notifications'] ?? [];
        return data
            .map((json) =>
                AppNotification.fromJson(json as Map<String, dynamic>))
            .toList();
      }

      throw SocialFailure.server(
        message: 'Failed to load notifications',
        statusCode: response.statusCode,
      );
    } on ApiException catch (e) {
      throw SocialFailure.fromApiException(e);
    } on SocketException {
      throw const SocialFailure.network(message: 'Network connection failed');
    } catch (e) {
      throw SocialFailure.unknown(
        message: 'Unexpected error loading notifications',
        originalException: e is Exception ? e : Exception(e.toString()),
      );
    }
  }

  /// Get the user's hydration races (challenges) with live scores
  Future<List<HydrationChallenge>> getChallenges() async {
    try {
      final response = await _apiService.get<Map<String, dynamic>>(
        '/friends/challenges/',
      );

      if (response.isSuccess && response.data != null) {
        final List<dynamic> data = response.data!['challenges'] ?? [];
        return data
            .map((json) =>
                HydrationChallenge.fromJson(json as Map<String, dynamic>))
            .toList();
      }

      throw SocialFailure.server(
        message: 'Failed to load challenges',
        statusCode: response.statusCode,
      );
    } on ApiException catch (e) {
      throw SocialFailure.fromApiException(e);
    } on SocketException {
      throw const SocialFailure.network(message: 'Network connection failed');
    } catch (e) {
      throw SocialFailure.unknown(
        message: 'Unexpected error loading challenges',
        originalException: e is Exception ? e : Exception(e.toString()),
      );
    }
  }

  /// Invite a friend to a hydration race
  Future<bool> createChallenge(
    String friendId, {
    int durationDays = 7,
    String? message,
  }) async {
    try {
      final response = await _apiService.post<Map<String, dynamic>>(
        '/friends/$friendId/challenge/',
        data: {
          'duration_days': durationDays,
          if (message != null) 'message': message,
        },
      );

      return response.isSuccess;
    } on ApiException catch (e) {
      throw SocialFailure.fromApiException(e);
    } on SocketException {
      throw const SocialFailure.network(message: 'Network connection failed');
    } catch (e) {
      throw SocialFailure.unknown(
        message: 'Unexpected error creating challenge',
        originalException: e is Exception ? e : Exception(e.toString()),
      );
    }
  }

  /// Gift coins to a friend (tặng xu). Returns the sender's new coin balance.
  /// Throws with a friendly message on failure (e.g. not enough coins).
  Future<int> giftCoins(String friendId, int amount) async {
    try {
      final response = await _apiService.post<Map<String, dynamic>>(
        '/friends/$friendId/gift/',
        data: {'amount': amount},
      );

      if (response.isSuccess && response.data != null) {
        return response.data!['new_balance'] as int? ?? 0;
      }

      throw SocialFailure.server(
        message: 'Không thể tặng xu',
        statusCode: response.statusCode,
      );
    } on ApiException catch (e) {
      throw SocialFailure.fromApiException(e);
    } on SocketException {
      throw const SocialFailure.network(message: 'Network connection failed');
    } catch (e) {
      throw SocialFailure.unknown(
        message: 'Unexpected error gifting coins',
        originalException: e is Exception ? e : Exception(e.toString()),
      );
    }
  }

  /// Accept or decline a pending race invite
  Future<bool> respondToChallenge(
    String challengeId, {
    required bool accept,
  }) async {
    try {
      final response = await _apiService.put<Map<String, dynamic>>(
        '/friends/challenge/$challengeId/',
        data: {'action': accept ? 'accept' : 'decline'},
      );

      return response.isSuccess;
    } on ApiException catch (e) {
      throw Exception('API error responding to challenge: ${e.message}');
    } catch (e) {
      throw Exception('Error responding to challenge: $e');
    }
  }
}
