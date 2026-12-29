import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:habit_monster/app.dart';
import 'package:habit_monster/core/audio/bgm.dart';
import 'package:habit_monster/core/auth/auth_service.dart';
import 'package:habit_monster/core/auth/login_prefs.dart';
import 'package:habit_monster/core/state/chat_history.dart';
import 'package:habit_monster/core/state/game_state.dart';
import 'package:habit_monster/core/state/local_game_repository.dart';
import 'package:habit_monster/core/state/study_timer.dart';
import 'package:habit_monster/core/state/unlocks.dart';
import 'package:habit_monster/data/results.dart';
import 'package:habit_monster/features/auth/login_screen.dart';
import 'package:habit_monster/features/chat/chat_controller.dart';
import 'package:habit_monster/features/shell/main_shell.dart';
import 'package:habit_monster/features/shell/withdraw_popup.dart';

/// 회원 탈퇴 (기획 2026-12-29-회원-탈퇴).

/// 이미 로그인된 채로 켜지는 가짜 인증. 탈퇴 응답을 테스트가 정한다.
class _Auth extends FakeAuthService {
  _Auth() : super(delay: Duration.zero);
  int withdrawCalls = 0;
  Completer<void>? hold; // 느린 서버
  AuthException? fail;

  @override
  Future<AuthSession?> restore() async => const AuthSession(
      userId: 'u1',
      provider: AuthProvider.email,
      email: 'me@habit.kr',
      accessToken: 'a',
      refreshToken: 'r',
      onboardingDone: true);

  @override
  Future<void> withdraw(AuthSession session) async {
    withdrawCalls++;
    if (hold != null) await hold!.future;
    if (fail != null) throw fail!;
  }
}

class _Remote implements TimerRemote {
  final calls = <String>[];
  Completer<void>? hold;
  @override
  Future<int> startTimer(String habitId) async {
    if (hold != null) await hold!.future;
    calls.add('start');
    return 7;
  }

  @override
  Future<void> pauseTimer(int id) async => calls.add('pause');
  @override
  Future<void> resumeTimer(int id) async => calls.add('resume');
  @override
  Future<void> stopTimer(int id, int focusMinutes) async => calls.add('stop');
}

class _SlowRepository extends LocalGameRepository {
  _SlowRepository(super.state);
  final hold = Completer<void>();

  @override
  Future<InterpretResult?> interpret({
    required String message,
    required List<(String, String)> history,
    required Map<String, double> draft,
    String? askingHabitId,
    Set<String> askedAgainHabitIds = const {},
  }) async {
    await hold.future;
    return super.interpret(message: message, history: history, draft: draft, askingHabitId: askingHabitId);
  }
}

const _network = AuthException('NETWORK', '서버에 연결할 수 없어요. 잠시 후 다시 시도해 주세요');
const _done = '탈퇴가 끝났어요. 그동안 고마웠어요';
const _agree = '모두 사라지는 걸 확인했어요';

Future<void> _tick() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  test('시연 모드: 탈퇴하면 로그인할 수 없고, 같은 이메일로 처음부터 다시 가입한다', () async {
    final svc = FakeAuthService(delay: Duration.zero);
    final s = await svc.signUpWithEmail(email: 'a@b.co', password: 'password1');
    await svc.completeOnboarding(s);
    await svc.withdraw(s);
    await expectLater(svc.signInWithEmail(email: 'a@b.co', password: 'password1'),
        throwsA(isA<AuthException>().having((e) => e.code, 'code', 'INVALID_CREDENTIALS')));
    final again = await svc.signUpWithEmail(email: 'a@b.co', password: 'password1');
    expect(again.userId, isNot(s.userId));
    expect(again.onboardingDone, isFalse);

    final k = await svc.signInWithProvider(AuthProvider.kakao);
    await svc.completeOnboarding(k);
    await svc.withdraw(k);
    expect((await svc.signInWithProvider(AuthProvider.kakao)).onboardingDone, isFalse);
  });

  test('저장된 이메일은 탈퇴한 계정의 것일 때만 지운다', () async {
    final store = MemoryLoginPrefsStore(const LoginPrefs(savedEmail: 'other@habit.kr'));
    final auth = AuthController(_Auth(), prefsStore: store);
    await auth.restore();
    expect(await auth.withdraw(), WithdrawResult.done);
    expect(store.value.savedEmail, 'other@habit.kr');
    expect(auth.session, isNull);
  });

  test('타이머 초기화: 서버에 끝내기를 보내지 않고, 늦게 온 시작 응답도 다시 저장하지 않는다', () async {
    final store = MemoryStudyTimerStore();
    final r = _Remote()..hold = Completer<void>();
    final t = StudyTimer(store: store)..remote = r;
    t.start('101');
    await t.reset();
    expect(t.idle, isTrue);
    expect(store.value, isNull);
    r.hold!.complete();
    await t.synced;
    expect(r.calls, ['start']);
    expect(t.serverTimerId, isNull);
    expect(store.value, isNull);
  });

  test('대화 화면이 닫힌 뒤 늦게 온 답은 지운 대화를 되살리지 않는다', () async {
    final store = MemoryChatHistoryStore();
    final state = GameState.sample();
    final repo = _SlowRepository(state);
    final c = ChatController(state: state, repository: repo, history: ChatHistory(store, 'u1'));
    await _tick();
    await c.start();
    final sending = c.sendText('물 마셨어');
    await _tick();
    c.dispose();
    store.values.clear(); // 탈퇴가 지움
    repo.hold.complete();
    await sending;
    await _tick();
    expect(store.values, isEmpty);
  });

  group('화면', () {
    late _Auth svc;

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    /// 홈까지 켠 뒤 설정 → 회원 탈퇴 창을 연다.
    Future<void> openPopup(WidgetTester tester, {Size size = const Size(390, 844)}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      FlutterSecureStorage.setMockInitialValues({
        'refresh_token': 'r',
        'login_last_provider': 'email',
        'login_saved_email': 'me@habit.kr',
        'chat_history.u1': '[]',
        'chat_history.u2': '[]',
        'unlock.fresh.u1': '1',
        'unlock.start.u1': '1',
        'unlock.open.u1': 'field,bag,gift,dex,stats', // "새 기능" 안내가 뜨지 않게
        'unlock.fresh.u2': '1',
        'habit.history': '{"2026-12-28":{"101":true}}',
        'quest.surprise.seen': '2026-12-28:A',
        'study_timer': '{"habitId":"101","startedAt":"${DateTime.now().toIso8601String()}"}',
      });
      svc = _Auth();
      await tester.pumpWidget(HabitMonsterApp(
        authService: svc,
        bgm: SilentBgm(),
        loginPrefs: SecureLoginPrefsStore(),
        timerStore: SecureStudyTimerStore(),
        unlockStore: SecureUnlockStore(),
        chatStore: SecureChatHistoryStore(),
      ));
      await settle(tester);
      expect(find.byType(MainShell), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('설정'));
      await settle(tester);
      await tester.ensureVisible(find.text('회원 탈퇴'));
      await tester.tap(find.text('회원 탈퇴'));
      await settle(tester);
      expect(find.text('탈퇴하면 되돌릴 수 없어요'), findsOneWidget);
    }

    Future<void> tapText(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pump();
      await tester.tap(find.text(text));
      await tester.pump();
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    }

    testWidgets('체크해야 탈퇴할 수 있고, 끝나면 로그인 화면 + 안내 + 이 계정의 기록만 지워진다', (tester) async {
      await openPopup(tester);
      await tapText(tester, '탈퇴하기');
      expect(svc.withdrawCalls, 0); // 체크 전

      await tapText(tester, _agree);
      await tapText(tester, '탈퇴하기');
      await settle(tester);
      expect(svc.withdrawCalls, 1);
      expect(find.byType(MainShell), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text(_done), findsOneWidget);
      expect(find.textContaining('최근에 이메일로'), findsNothing);

      final left = await const FlutterSecureStorage().readAll();
      expect(left.keys.toSet(), {
        'refresh_token', // 토큰은 인증 서비스가 지운다 (http_auth_test) — 여기선 가짜 서비스
        'login_remember_email',
        'login_auto',
        'chat_history.u2',
        'unlock.fresh.u2',
      });
      await finish(tester);
    });

    testWidgets('처리 중엔 다시 눌러도 한 번만 보내고, 뒤로가기 · 바깥 누르기로 닫히지 않는다', (tester) async {
      await openPopup(tester);
      svc.hold = Completer<void>();
      await tapText(tester, _agree);
      await tapText(tester, '탈퇴하기');
      expect(find.text('탈퇴하는 중…'), findsOneWidget);
      await tester.tap(find.text('탈퇴하는 중…'));
      await tester.binding.handlePopRoute();
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);
      expect(find.text('탈퇴하는 중…'), findsOneWidget);
      expect(svc.withdrawCalls, 1);
      svc.hold!.complete();
      await settle(tester);
      expect(find.byType(LoginScreen), findsOneWidget);
      await finish(tester);
    });

    testWidgets('서버가 실패하면 창에 이유를 보여 주고, 기록은 그대로이며 다시 시도할 수 있다', (tester) async {
      await openPopup(tester);
      svc.fail = _network;
      await tapText(tester, _agree);
      await tapText(tester, '탈퇴하기');
      await settle(tester);
      expect(find.text(_network.message), findsOneWidget);
      expect(find.byType(MainShell), findsOneWidget);
      final left = await const FlutterSecureStorage().readAll();
      expect(left.keys, containsAll(['chat_history.u1', 'unlock.fresh.u1', 'habit.history', 'study_timer']));

      svc.fail = null;
      await tapText(tester, '탈퇴하기');
      await settle(tester);
      expect(svc.withdrawCalls, 2);
      expect(find.byType(LoginScreen), findsOneWidget);
      await finish(tester);
    });

    testWidgets('로그인이 풀려 있으면 탈퇴됐다고 하지 않고 로그인 화면에서 확인을 부탁한다', (tester) async {
      await openPopup(tester);
      svc.fail = const AuthException('INVALID_TOKEN', '다시 로그인해 주세요');
      await tapText(tester, _agree);
      await tapText(tester, '탈퇴하기');
      await settle(tester);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text(_done), findsNothing);
      expect(find.textContaining('로그인이 풀렸어요'), findsOneWidget);
      final left = await const FlutterSecureStorage().readAll();
      expect(left.keys, containsAll(['chat_history.u1', 'habit.history'])); // 됐는지 모르니 남긴다
      await finish(tester);
    });

    testWidgets('취소와 뒤로가기는 아무것도 바꾸지 않는다', (tester) async {
      await openPopup(tester);
      await tapText(tester, '취소');
      await settle(tester);
      expect(find.text('탈퇴하면 되돌릴 수 없어요'), findsNothing);
      expect(find.byType(MainShell), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('설정'));
      await settle(tester);
      await tester.tap(find.text('회원 탈퇴'));
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('탈퇴하면 되돌릴 수 없어요'), findsNothing);
      expect(svc.withdrawCalls, 0);
      await finish(tester);
    });

    testWidgets('360폭 · 글자 2배에서도 넘치지 않고 끝까지 누를 수 있다', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      svc = _Auth()..fail = _network;
      final auth = AuthController(svc);
      await auth.restore();
      await tester.pumpWidget(AuthScope(notifier: auth, child: const MaterialApp(home: WithdrawPopup())));
      await tapText(tester, _agree);
      await tapText(tester, '탈퇴하기');
      await settle(tester);
      expect(svc.withdrawCalls, 1);
      await tester.ensureVisible(find.text(_network.message));
      await tapText(tester, '탈퇴하기');
      expect(svc.withdrawCalls, 2);
    });
  });
}
