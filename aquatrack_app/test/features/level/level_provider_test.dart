import 'package:aquatrack_app/core/repositories/level_repository.dart';
import 'package:aquatrack_app/core/utils/level_name.dart';
import 'package:aquatrack_app/core/utils/number_format.dart';
import 'package:aquatrack_app/features/auth/domain/auth_service.dart';
import 'package:aquatrack_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:aquatrack_app/features/avatars/data/avatar_catalog.dart';
import 'package:aquatrack_app/features/level/providers/level_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthService implements AuthService {
  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SignedInAuth extends AuthStateNotifier {
  _SignedInAuth() : super(authService: _FakeAuthService()) {
    state = AuthState(isAuthenticated: true, lastUpdated: DateTime(2026));
  }

  @override
  // ignore: must_call_super
  set state(AuthState value) => super.state =
      value.isAuthenticated ? value : value.copyWith(isAuthenticated: true);
}

class _FakeLevelRepository implements LevelRepository {
  LevelInfo? info;
  int calls = 0;

  _FakeLevelRepository(this.info);

  @override
  Future<LevelApiResponse<LevelInfo>> getCurrentLevel() async {
    calls++;
    final value = info;
    return value == null
        ? LevelApiResponse.error('SocketException: Failed host lookup')
        : LevelApiResponse.success(value);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LevelInfo _info(int level, int xp, int need) => LevelInfo(
      currentLevel: level,
      currentXP: xp,
      xpForNextLevel: need,
      xpToNextLevel: need - xp,
      levelProgressPercentage: xp / need * 100,
      totalXPEarned: 0,
    );

(ProviderContainer, _FakeLevelRepository) _setUp(LevelInfo? info) {
  final repo = _FakeLevelRepository(info);
  final container = ProviderContainer(
    overrides: [
      authStateProvider.overrideWith((ref) => _SignedInAuth()),
      levelRepositoryProvider.overrideWithValue(repo),
    ],
  );
  container.listen(levelNotifierProvider, (_, __) {});
  addTearDown(container.dispose);
  return (container, repo);
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  test('offline is an error, never "level 1 with 0 XP"', () async {
    final (container, _) = _setUp(null);
    await _settle();
    final state = container.read(levelNotifierProvider);
    expect(state.hasError, isTrue);
    expect(state.valueOrNull, isNull);
  });

  test('numbers come from the server as they are', () async {
    final (container, repo) = _setUp(_info(7, 420, 1150));
    final level = await container.read(levelNotifierProvider.future);
    expect(
      (level.currentLevel, level.currentXP, level.nextLevelXP),
      (7, 420, 1150),
    );
    expect(repo.calls, greaterThan(0));
  });

  test('a drink that crosses a level carries the celebration once', () async {
    final (container, _) = _setUp(_info(7, 1140, 1150));
    await container.read(levelNotifierProvider.future);
    final notifier = container.read(levelNotifierProvider.notifier);

    await notifier.syncFromServer(
      currentLevel: 8,
      currentXp: 10,
      nextLevelXp: 1300,
      coinsAwarded: 70,
    );
    final event =
        container.read(levelNotifierProvider).requireValue.pendingLevelUp;
    expect((event?.fromLevel, event?.toLevel, event?.coinsAwarded), (7, 8, 70));
    expect(event?.rankName, 'Người uống đều');

    await notifier.clearLevelUp();
    final after = container.read(levelNotifierProvider).requireValue;
    expect(after.pendingLevelUp, isNull);
    expect(after.currentLevel, 8);
  });

  test('back online: the next drink fills in the level without a false party',
      () async {
    final (container, _) = _setUp(null);
    await _settle();
    await container.read(levelNotifierProvider.notifier).syncFromServer(
          currentLevel: 7,
          currentXp: 440,
          nextLevelXp: 1150,
        );
    final level = container.read(levelNotifierProvider).requireValue;
    expect((level.currentLevel, level.currentXP), (7, 440));
    expect(level.pendingLevelUp, isNull);
  });

  test('rank names are plain Vietnamese and change with the level', () {
    final names = [1, 5, 10, 20, 30, 40, 50].map(levelNameFor).toList();
    expect(names.toSet(), hasLength(7));
    for (final name in names) {
      expect(name.toLowerCase(), isNot(contains('hydration')));
      expect(name.toLowerCase(), isNot(contains('ninja')));
    }
  });

  test('every avatar can really be unlocked', () {
    for (final spec in kAvatarCatalog) {
      final unlock = spec.unlock;
      expect(
        unlock.levelReq != null ||
            unlock.streakReq != null ||
            unlock.coinPrice != null,
        isTrue,
        reason: spec.id,
      );
    }
  });

  test('thousands use dots', () {
    expect(
      [0, 999, 1000, 12350, 1000000, -2500].map(formatThousands),
      ['0', '999', '1.000', '12.350', '1.000.000', '-2.500'],
    );
  });
}
