import 'dart:async';

import 'package:aquatrack_app/core/models/intake_log.dart' as core_models;
import 'package:aquatrack_app/core/models/intake_log_with_achievements.dart';
import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/providers/user_stats_provider.dart';
import 'package:aquatrack_app/core/repositories/coach_repository.dart';
import 'package:aquatrack_app/core/repositories/intake_repository.dart';
import 'package:aquatrack_app/core/storage/confirmed_summary_cache.dart';
import 'package:aquatrack_app/core/storage/intake_outbox.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/auth/domain/entities/user.dart';
import 'package:aquatrack_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:aquatrack_app/features/coach/coach_screen_redesign.dart';
import 'package:aquatrack_app/features/coach/models/chat_message.dart';
import 'package:aquatrack_app/features/coach/providers/coach_chat_provider.dart';
import 'package:aquatrack_app/features/home/providers/home_provider.dart';
import 'package:aquatrack_app/features/level/providers/level_data_provider.dart';
import 'package:aquatrack_app/features/level/providers/level_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../home/home_test_helpers.dart';

/// Fake ApiClient returning payloads matching the exact backend FastAPI schemas
/// in `aquatrack_backend/app/schemas/conversation.py`.
class _FakeCoachApiClient implements ApiClient {
  final List<Map<String, dynamic>> postedBodies = [];
  final List<Map<String, dynamic>> historyQueries = [];
  final List<Map<String, dynamic>> sessionQueries = [];

  Future<Map<String, dynamic>> Function(Map<String, dynamic>? query)?
      onGetSessions;
  Future<Map<String, dynamic>> Function(Map<String, dynamic>? query)?
      onGetHistory;
  Future<Map<String, dynamic>> Function(Map<String, dynamic> body)? onSend;

  @override
  Future<ApiResponse<T>> get<T>(
    String endpoint, {
    Map<String, dynamic>? queryParams,
    T Function(dynamic)? fromJson,
  }) async {
    Map<String, dynamic> data;
    if (endpoint == '/coach/conversation/sessions') {
      sessionQueries.add(queryParams ?? const {});
      data = await (onGetSessions?.call(queryParams) ??
          Future.value({'sessions': <dynamic>[], 'total_count': 0}));
    } else if (endpoint == '/coach/conversation/history') {
      historyQueries.add(queryParams ?? const {});
      data = await (onGetHistory?.call(queryParams) ??
          Future.value({
            'session_id': queryParams?['session_id'] ?? '',
            'total_messages': 0,
            'messages': <dynamic>[],
            'has_more': false,
            'next_page': null,
          }));
    } else {
      throw ApiException('Not found', 404);
    }

    return ApiResponse<T>(
      data: fromJson != null ? fromJson(data) : data as T,
      statusCode: 200,
      message: 'OK',
    );
  }

  @override
  Future<ApiResponse<T>> post<T>(
    String endpoint, {
    dynamic data,
    T Function(dynamic)? fromJson,
  }) async {
    final map = Map<String, dynamic>.from(data as Map);
    postedBodies.add(map);
    final res = await (onSend?.call(map) ??
        Future.value(_buildSendResponse(
          sessionId: (map['session_id'] as String?) ?? 'sess_new',
          userContent: map['content'] as String,
          aiContent: 'Bạn đang giữ nhịp uống nước khá đều.',
        )));
    return ApiResponse<T>(
      data: fromJson != null ? fromJson(res) : res as T,
      statusCode: 200,
      message: 'OK',
    );
  }

  @override
  Future<ApiResponse<T>> delete<T>(
    String endpoint, {
    T Function(dynamic)? fromJson,
  }) async {
    final data = {'message': 'Session archived successfully'};
    return ApiResponse<T>(
      data: fromJson != null ? fromJson(data) : data as T,
      statusCode: 200,
      message: 'OK',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _buildSendResponse({
  required String sessionId,
  required String userContent,
  required String aiContent,
  List<Map<String, dynamic>> quickReplies = const [],
}) {
  return {
    'message_id': 'ai_1',
    'session_id': sessionId,
    'user_message': {
      'id': 10,
      'message_id': 'usr_1',
      'session_id': sessionId,
      'content': userContent,
      'message_type': 'user',
      'ai_message_type': null,
      'quick_replies': null,
      'context_data': null,
      'created_at': '2026-05-10T08:00:00Z',
      'updated_at': null,
      'is_deleted': false,
    },
    'ai_response': {
      'id': 11,
      'message_id': 'ai_1',
      'session_id': sessionId,
      'content': aiContent,
      'message_type': 'ai',
      'ai_message_type': 'text',
      'quick_replies': quickReplies,
      'context_data': null,
      'created_at': '2026-05-10T08:00:02Z',
      'updated_at': null,
      'is_deleted': false,
    },
  };
}

class _SwitchableAuth extends StateNotifier<AuthState>
    implements AuthStateNotifier {
  _SwitchableAuth(String? userId) : super(_stateFor(userId));

  static AuthState _stateFor(String? userId) {
    if (userId == null) {
      return AuthState(
        isAuthenticated: false,
        lastUpdated: DateTime(2026, 5, 10),
      );
    }
    return AuthState(
      isAuthenticated: true,
      currentUser: User(
        id: userId,
        email: '$userId@test.com',
        username: userId,
        dailyGoalMl: 2000,
        createdAt: DateTime(2026, 1, 1),
      ),
      lastUpdated: DateTime(2026, 5, 10),
    );
  }

  void switchTo(String? userId) => state = _stateFor(userId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SpyCoachIntakeRepo extends IntakeRepository {
  final List<({int volumeMl, String liquidType, String source})> logged = [];

  @override
  Future<core_models.DailySummaryResponse> getTodaySummary() async {
    return core_models.DailySummaryResponse(
      date: DateTime(2026, 5, 10),
      logCount: logged.length,
      totalVolumeMl: logged.fold(0, (s, e) => s + e.volumeMl),
      totalEffectiveMl: logged.fold(0, (s, e) => s + e.volumeMl),
      totalXpEarned: logged.length * 20,
    );
  }

  @override
  Future<List<core_models.IntakeLog>> getTodayIntakeLogs() async => const [];

  @override
  Future<IntakeLogWithAchievements> createIntakeLog({
    required int volumeMl,
    required String liquidType,
    String? temperature,
    String? location,
    String? moodBefore,
    String source = 'manual',
    String? clientLogId,
    DateTime? loggedAt,
  }) async {
    logged.add((volumeMl: volumeMl, liquidType: liquidType, source: source));
    final now = DateTime(2026, 5, 10, 14, 0);
    final log = core_models.IntakeLog(
      id: 'srv_${logged.length}',
      userId: 'user_a',
      clientLogId: clientLogId,
      volumeMl: volumeMl,
      liquidType: liquidType,
      hydrationFactor: 1.0,
      effectiveVolumeMl: volumeMl,
      xpEarned: 20,
      bonusXp: 0,
      loggedAt: now,
      createdAt: now,
      source: source,
      isValidated: true,
    );
    return IntakeLogWithAchievements(intakeLog: log, achievements: const []);
  }
}

class _MemOutbox implements IntakeOutboxStore {
  final Map<String, OutboxDrinkItem> _map = {};
  @override
  Future<List<OutboxDrinkItem>> loadForUser(String userId) async =>
      _map.values.where((e) => e.userId == userId).toList();
  @override
  Future<void> put(OutboxDrinkItem item) async =>
      _map['${item.userId}:${item.clientLogId}'] = item;
  @override
  Future<void> remove(String userId, String clientLogId) async =>
      _map.remove('$userId:$clientLogId');
}

class _MemCache implements ConfirmedSummaryCache {
  @override
  Future<ConfirmedDaySnapshot?> load(String userId, String dateKey) async =>
      null;
  @override
  Future<void> save(String userId, ConfirmedDaySnapshot snapshot) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Coach quick-reply contract parser', () {
    test('parses log_water:<ml>, navigation actions, and fallback text', () {
      final log = parseCoachQuickReplyAction(
        const QuickReply(id: '1', text: 'Ghi 250 ml', action: 'log_water:250'),
      );
      expect(log.kind, CoachQuickReplyKind.logWater);
      expect(log.volumeMl, 250);

      expect(
        parseCoachQuickReplyAction(
          const QuickReply(id: '2', text: 'Thống kê', action: 'open_stats'),
        ).kind,
        CoachQuickReplyKind.openStats,
      );
      expect(
        parseCoachQuickReplyAction(
          const QuickReply(
              id: '3', text: 'Nhắc uống', action: 'open_reminders'),
        ).kind,
        CoachQuickReplyKind.openReminders,
      );
      expect(
        parseCoachQuickReplyAction(
          const QuickReply(id: '4', text: 'Cơ thể', action: 'open_body'),
        ).kind,
        CoachQuickReplyKind.openBody,
      );

      // Bare log_water without a number, null, or unknown -> send text.
      for (final action in [null, '', 'log_water', 'log_water:0', 'unknown']) {
        final intent = parseCoachQuickReplyAction(
          QuickReply(id: 'x', text: 'Gợi ý thêm', action: action),
        );
        expect(intent.kind, CoachQuickReplyKind.sendMessage);
        expect(intent.text, 'Gợi ý thêm');
      }
    });
  });

  group('CoachChatNotifier & CoachRepository behavior', () {
    test(
        'loads latest session with limit=1, paginates older messages, sends '
        'no fabricated context, and isolates accounts on sign-out/sign-in',
        () async {
      final api = _FakeCoachApiClient();
      var currentUser = 'user_a';
      api.onGetSessions = (q) async {
        if (currentUser == 'user_b') {
          return {'sessions': <dynamic>[], 'total_count': 0};
        }
        return {
          'sessions': [
            {
              'id': 1,
              'session_id': 'sess_existing',
              'user_id': 'user_a',
              'title': 'Hôm nay',
              'total_messages': 4,
              'last_message_at': '2026-05-10T09:00:00Z',
              'is_active': true,
              'is_archived': false,
              'created_at': '2026-05-10T07:00:00Z',
            },
          ],
          'total_count': 1,
        };
      };

      api.onGetHistory = (q) async {
        final page = q?['page'] as int? ?? 1;
        if (page == 1) {
          return {
            'session_id': 'sess_existing',
            'total_messages': 2,
            'messages': [
              {
                'id': 3,
                'message_id': 'm3',
                'session_id': 'sess_existing',
                'content': 'Tin mới 1',
                'message_type': 'user',
                'created_at': '2026-05-10T08:50:00Z',
                'is_deleted': false,
              },
              {
                'id': 4,
                'message_id': 'm4',
                'session_id': 'sess_existing',
                'content': 'Coach trả lời 2',
                'message_type': 'ai',
                'created_at': '2026-05-10T09:00:00Z',
                'is_deleted': false,
              },
            ],
            'has_more': true,
            'next_page': 2,
          };
        }
        return {
          'session_id': 'sess_existing',
          'total_messages': 2,
          'messages': [
            {
              'id': 1,
              'message_id': 'm1',
              'session_id': 'sess_existing',
              'content': 'Tin cũ 1',
              'message_type': 'user',
              'created_at': '2026-05-10T07:00:00Z',
              'is_deleted': false,
            },
            {
              'id': 2,
              'message_id': 'm2',
              'session_id': 'sess_existing',
              'content': 'Coach cũ 2',
              'message_type': 'ai',
              'created_at': '2026-05-10T07:01:00Z',
              'is_deleted': false,
            },
          ],
          'has_more': false,
          'next_page': null,
        };
      };

      final auth = _SwitchableAuth('user_a');
      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((ref) => auth),
          coachRepositoryProvider.overrideWithValue(
            CoachRepository(apiClient: api),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(coachChatNotifierProvider);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(api.sessionQueries.first['limit'], 1);
      final state1 = container.read(coachChatNotifierProvider);
      expect(state1.sessionId, 'sess_existing');
      expect(state1.messages.map((m) => m.content).toList(),
          ['Tin mới 1', 'Coach trả lời 2']);
      expect(state1.hasMoreHistory, isTrue);

      // Load older page (page 2) -> prepended before page 1.
      await container
          .read(coachChatNotifierProvider.notifier)
          .loadOlderMessages();
      final state2 = container.read(coachChatNotifierProvider);
      expect(
        state2.messages.map((m) => m.content).toList(),
        ['Tin cũ 1', 'Coach cũ 2', 'Tin mới 1', 'Coach trả lời 2'],
      );
      expect(state2.hasMoreHistory, isFalse);

      // Send a message -> NO fabricated total_today/daily_goal in context.
      await container
          .read(coachChatNotifierProvider.notifier)
          .sendMessage('Chiều nay uống sao?');
      expect(api.postedBodies.last['context'], isEmpty);
      expect(api.postedBodies.last['session_id'], 'sess_existing');

      // Sign out User A, sign in as User B -> NEVER shows User A's messages.
      currentUser = 'user_b';
      auth.switchTo(null);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      auth.switchTo('user_b');
      container.read(coachChatNotifierProvider);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final stateB = container.read(coachChatNotifierProvider);
      expect(stateB.messages, isEmpty);
      expect(stateB.sessionId, isNull);
    });

    test(
        'failed send keeps user text with retry and adds NO invented Coach '
        'reply; double-tap sends only once; 429 formats Vietnamese', () async {
      final api = _FakeCoachApiClient();
      final completer = Completer<Map<String, dynamic>>();
      var sendAttempts = 0;

      api.onSend = (body) {
        sendAttempts++;
        if (sendAttempts == 1) return completer.future;
        return Future.value(_buildSendResponse(
          sessionId: 'sess_1',
          userContent: body['content'] as String,
          aiContent: 'Đã trả lời thành công.',
        ));
      };

      final notifier = CoachChatNotifier(
        coachRepository: CoachRepository(apiClient: api),
        isAuthenticated: true,
        autoLoad: false,
      );

      // Rapid double tap sends only ONCE.
      final f1 = notifier.sendMessage('Mình uống đủ chưa?');
      final f2 = notifier.sendMessage('Mình uống đủ chưa?');
      expect(sendAttempts, 1);

      // Fail first attempt with HTTP 429 (30 seconds).
      completer.completeError(
        const ApiException('Too many requests', 429, null, 30),
      );
      await Future.wait([f1, f2]);

      expect(notifier.state.messages, hasLength(1));
      final failed = notifier.state.messages.first;
      expect(failed.isFromUser, isTrue);
      expect(failed.sendFailed, isTrue);
      expect(
        failed.failureMessage,
        'Bạn thao tác hơi nhanh. Thử lại sau 30 giây.',
      );

      // Retry succeeds and adds real Coach reply.
      await notifier.retryMessage(failed.id);
      expect(sendAttempts, 2);
      expect(notifier.state.messages, hasLength(2));
      expect(notifier.state.messages.last.isFromUser, isFalse);
      expect(notifier.state.messages.last.content, 'Đã trả lời thành công.');
    });

    testWidgets(
        'log_water:250 logs water with source coach without sending a chat '
        'message, and navigation actions route cleanly', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final api = _FakeCoachApiClient();
      api.onGetSessions = (_) async => {
            'sessions': [
              {
                'id': 1,
                'session_id': 'sess_qr',
                'user_id': 'user_a',
                'total_messages': 1,
                'last_message_at': '2026-05-10T09:00:00Z',
                'is_active': true,
                'is_archived': false,
                'created_at': '2026-05-10T09:00:00Z',
              },
            ],
            'total_count': 1,
          };
      api.onGetHistory = (_) async => {
            'session_id': 'sess_qr',
            'total_messages': 1,
            'messages': [
              {
                'id': 1,
                'message_id': 'ai_qr',
                'session_id': 'sess_qr',
                'content': 'Chiều nay bạn có thể uống thêm một ly nước lọc.',
                'message_type': 'ai',
                'quick_replies': [
                  {
                    'id': 'qr_log',
                    'text': 'Ghi 250 ml ngay',
                    'action': 'log_water:250',
                  },
                  {
                    'id': 'qr_body',
                    'text': 'Xem cơ thể',
                    'action': 'open_body',
                  },
                ],
                'created_at': '2026-05-10T09:00:00Z',
                'is_deleted': false,
              },
            ],
            'has_more': false,
            'next_page': null,
          };

      final intakeRepo = _SpyCoachIntakeRepo();
      final navigated = <String>[];

      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((ref) => _SwitchableAuth('user_a')),
          coachRepositoryProvider.overrideWithValue(
            CoachRepository(apiClient: api),
          ),
          intakeRepositoryProvider.overrideWithValue(intakeRepo),
          intakeOutboxStoreProvider.overrideWithValue(_MemOutbox()),
          confirmedSummaryCacheProvider.overrideWithValue(_MemCache()),
          homeNowProvider.overrideWithValue(() => DateTime(2026, 5, 10, 14, 0)),
          outboxBackoffProvider.overrideWithValue(const [Duration(hours: 1)]),
          connectivityOnlineStreamProvider
              .overrideWithValue(const Stream<bool>.empty()),
          levelNotifierProvider
              .overrideWith(() => StubLevelNotifier(buildLevelState())),
          levelDataProvider.overrideWith(
            (ref) async => const LevelData(
              currentLevel: 2,
              currentXP: 40,
              nextLevelXP: 250,
              achievements: [],
            ),
          ),
          userStatsProvider.overrideWith(
            (ref) async => buildUserStats(goalMl: 2000, streak: 3),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.3),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: CoachScreenRedesign(onNavigateRoute: navigated.add),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Coach'), findsOneWidget);
      expect(find.textContaining('AQUA AI'), findsNothing);
      expect(
        find.text(
          'Coach đưa ra gợi ý chung, không thay lời khuyên của bác sĩ.',
        ),
        findsOneWidget,
      );

      // Tap log_water:250 -> logs water with source 'coach', sends NO chat msg.
      await tester.tap(find.text('Ghi 250 ml ngay'));
      await tester.pumpAndSettle();

      expect(api.postedBodies, isEmpty);
      expect(intakeRepo.logged, hasLength(1));
      expect(intakeRepo.logged.first.volumeMl, 250);
      expect(intakeRepo.logged.first.source, 'coach');
      expect(find.textContaining('Đã ghi 250 ml'), findsOneWidget);
      // Used once, it is gone; the same drink cannot be logged twice.
      expect(find.text('Ghi 250 ml ngay'), findsNothing);

      // Tap open_body -> routes to /body.
      await tester.tap(find.text('Xem cơ thể'));
      await tester.pumpAndSettle();
      expect(navigated, ['/body']);
      expect(tester.takeException(), isNull);
    });
  });

  group('reading and tapping in the conversation', () {
    Map<String, dynamic> message(
      int id, {
      bool fromUser = false,
      List<Map<String, dynamic>>? quickReplies,
    }) =>
        {
          'id': id,
          'message_id': 'm$id',
          'session_id': 'sess',
          'content': 'Tin số $id',
          'message_type': fromUser ? 'user' : 'ai',
          'quick_replies': quickReplies,
          'created_at': '2026-05-10T09:00:00Z',
          'is_deleted': false,
        };

    Map<String, dynamic> page(
      List<Map<String, dynamic>> messages, {
      int? next,
    }) =>
        {
          'session_id': 'sess',
          'total_messages': messages.length,
          'messages': messages,
          'has_more': next != null,
          'next_page': next,
        };

    Future<_SpyCoachIntakeRepo> open(
      WidgetTester tester,
      _FakeCoachApiClient api,
    ) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      api.onGetSessions = (_) async => {
            'sessions': [
              {
                'id': 1,
                'session_id': 'sess',
                'user_id': 'user_a',
                'total_messages': 1,
                'last_message_at': '2026-05-10T09:00:00Z',
                'created_at': '2026-05-10T09:00:00Z',
              },
            ],
            'total_count': 1,
          };
      final intakeRepo = _SpyCoachIntakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateProvider.overrideWith((ref) => _SwitchableAuth('user_a')),
            coachRepositoryProvider.overrideWithValue(
              CoachRepository(apiClient: api),
            ),
            intakeRepositoryProvider.overrideWithValue(intakeRepo),
            intakeOutboxStoreProvider.overrideWithValue(_MemOutbox()),
            confirmedSummaryCacheProvider.overrideWithValue(_MemCache()),
            homeNowProvider
                .overrideWithValue(() => DateTime(2026, 5, 10, 14, 0)),
            connectivityOnlineStreamProvider
                .overrideWithValue(const Stream<bool>.empty()),
            levelNotifierProvider
                .overrideWith(() => StubLevelNotifier(buildLevelState())),
            levelDataProvider.overrideWith(
              (ref) async => const LevelData(
                currentLevel: 2,
                currentXP: 40,
                nextLevelXP: 250,
                achievements: [],
              ),
            ),
            userStatsProvider.overrideWith(
              (ref) async => buildUserStats(goalMl: 2000, streak: 3),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: const CoachScreenRedesign(),
          ),
        ),
      );
      return intakeRepo;
    }

    const logReply = {
      'id': 'q1',
      'text': 'Ghi 250 ml',
      'action': 'log_water:250',
    };

    testWidgets('opens at the newest message and stays put for older ones',
        (tester) async {
      final api = _FakeCoachApiClient();
      api.onGetHistory = (q) async => q?['page'] == 1
          ? page([for (var i = 51; i <= 100; i++) message(i)], next: 2)
          : page([for (var i = 1; i <= 50; i++) message(i)]);
      await open(tester, api);
      await tester.pumpAndSettle();
      expect(find.text('Tin số 100'), findsOneWidget);

      // Pull down until the older page has been asked for once.
      for (var i = 0; i < 60 && api.historyQueries.length < 2; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, 300));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(api.historyQueries, hasLength(2));
      expect(find.text('Tin số 100'), findsNothing);
      expect(
        [for (var i = 40; i <= 60; i++) i]
            .any((i) => find.text('Tin số $i').evaluate().isNotEmpty),
        isTrue,
        reason: 'the reader stays where the two pages meet',
      );
    });

    testWidgets('tapping "Ghi 250 ml" twice logs one drink', (tester) async {
      final api = _FakeCoachApiClient();
      api.onGetHistory = (_) async => page([
            message(1, quickReplies: [logReply]),
          ]);
      final intakeRepo = await open(tester, api);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ghi 250 ml'));
      await tester.tap(find.text('Ghi 250 ml'));
      await tester.pumpAndSettle();

      expect(intakeRepo.logged, hasLength(1));
    });

    testWidgets('only the newest answer offers buttons', (tester) async {
      final api = _FakeCoachApiClient();
      api.onGetHistory = (_) async => page([
            message(1, quickReplies: [logReply]),
            message(2, fromUser: true),
            message(3, quickReplies: [
              {'id': 'q2', 'text': 'Xem thống kê', 'action': 'open_stats'},
            ]),
          ]);
      await open(tester, api);
      await tester.pumpAndSettle();

      expect(find.text('Xem thống kê'), findsOneWidget);
      expect(find.text('Ghi 250 ml'), findsNothing);
    });

    testWidgets('nothing can be sent while the conversation loads',
        (tester) async {
      final api = _FakeCoachApiClient();
      final history = Completer<Map<String, dynamic>>();
      api.onGetHistory = (_) => history.future;
      await open(tester, api);
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'Chào Coach');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pump();
      expect(api.postedBodies, isEmpty);

      history.complete(page([message(1)]));
      await tester.pumpAndSettle();
      expect(find.text('Chào Coach'), findsOneWidget, reason: 'text is kept');
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();
      expect(api.postedBodies, hasLength(1));
    });
  });
}
