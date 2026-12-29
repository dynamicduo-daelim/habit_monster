import 'dart:async';

import 'package:flutter/widgets.dart';

import 'login_prefs.dart';

/// 로그인 수단 (DB `identity.auth_provider`).
enum AuthProvider { email, kakao, google }

/// 로그인된 사용자. 토큰은 로그인 응답, 나머지는 `GET /me` 응답 (`backend/README.md` 인증 API).
class AuthSession {
  const AuthSession({
    required this.userId,
    required this.provider,
    required this.accessToken,
    required this.refreshToken,
    this.email,
    this.nickname,
    this.onboardingDone = false,
  });

  final String userId;
  final AuthProvider provider;
  final String? email;
  final String? nickname;

  /// 온보딩을 끝냈는지 (DB `identity.users.onboarded_at`이 있으면 끝).
  final bool onboardingDone;

  final String accessToken;
  final String refreshToken;

  AuthSession copyWith({bool? onboardingDone}) => AuthSession(
        userId: userId,
        provider: provider,
        accessToken: accessToken,
        refreshToken: refreshToken,
        email: email,
        nickname: nickname,
        onboardingDone: onboardingDone ?? this.onboardingDone,
      );
}

/// 인증 오류. [code]는 서버 오류 코드와 같다.
class AuthException implements Exception {
  const AuthException(this.code, this.message);

  /// 서버: INVALID_CREDENTIALS · EMAIL_TAKEN · EMAIL_REGISTERED_WITH_OTHER_METHOD · WEAK_PASSWORD · INVALID_EMAIL
  ///       · INVALID_TOKEN · TOKEN_EXPIRED · INVALID_PROVIDER_TOKEN · ACCOUNT_WITHDRAWN …
  /// 앱: CANCELED(사용자 취소) · NETWORK · SOCIAL_FAILED · UNSUPPORTED(웹) · SERVER
  final String code;

  /// 화면에 그대로 보여줄 문구.
  final String message;

  @override
  String toString() => 'AuthException($code)';
}

/// 로그인 · 회원가입 · 로그아웃. 화면은 이 인터페이스만 쓴다.
///
/// `API_BASE_URL`을 주고 빌드하면 [HttpAuthService](Spring 서버 + 카카오 · 구글 SDK),
/// 없으면 [FakeAuthService](앱 안에서만 동작)를 쓴다 — `main.dart`.
abstract class AuthService {
  /// 앱을 켤 때 저장된 로그인 복원 (없으면 null).
  Future<AuthSession?> restore();

  Future<AuthSession> signUpWithEmail({required String email, required String password});
  Future<AuthSession> signInWithEmail({required String email, required String password});

  /// 카카오 · 구글 로그인 (처음이면 자동 가입).
  Future<AuthSession> signInWithProvider(AuthProvider provider);

  /// 온보딩을 끝냈다고 기억한다. 서버 모드에선 온보딩 제출(`POST /onboarding`)이 이미 서버에 기록하므로 할 일이 없다.
  Future<void> completeOnboarding(AuthSession session);

  Future<void> signOut(AuthSession session);

  /// 회원 탈퇴 (서버 `DELETE /me`). 서버가 받아들인 뒤에만 돌아오고, 실패하면 [AuthException] — 그때는 아무것도 바뀌지 않는다.
  Future<void> withdraw(AuthSession session);

  /// 이 기기에 저장된 로그인(refresh 토큰)을 지운다 — 자동 로그인을 끈 채 앱을 켰을 때. 서버에는 알리지 않는다.
  Future<void> forgetSavedLogin();
}

/// 입력 검사 (서버도 같은 규칙으로 다시 검사한다).
class AuthRules {
  AuthRules._();
  static const int minPasswordLength = 8;
  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String normalizeEmail(String email) => email.trim().toLowerCase();

  static String? emailError(String email) =>
      _email.hasMatch(normalizeEmail(email)) ? null : '이메일 주소를 확인해 주세요';

  static String? passwordError(String password) =>
      password.length >= minPasswordLength ? null : '비밀번호는 $minPasswordLength자 이상이에요';
}

/// 서버 없이 앱 안에서만 동작하는 가짜 인증 (개발 · 시연용). 앱을 끄면 가입 정보도 사라진다.
class FakeAuthService implements AuthService {
  FakeAuthService({this.delay = const Duration(milliseconds: 400)});

  /// 네트워크처럼 보이게 하는 지연.
  final Duration delay;

  final Map<String, ({String password, String userId, bool onboardingDone})> _emailUsers = {};
  final Map<AuthProvider, bool> _socialOnboarded = {};
  int _seq = 0;

  AuthSession _session(AuthProvider p, String userId, {String? email, bool onboardingDone = false}) => AuthSession(
        userId: userId,
        provider: p,
        email: email,
        onboardingDone: onboardingDone,
        accessToken: 'fake-access-$userId',
        refreshToken: 'fake-refresh-$userId-${_seq++}',
      );

  @override
  Future<AuthSession?> restore() async => null;

  @override
  Future<AuthSession> signUpWithEmail({required String email, required String password}) async {
    await Future<void>.delayed(delay);
    final e = AuthRules.normalizeEmail(email);
    final emailErr = AuthRules.emailError(e);
    if (emailErr != null) throw AuthException('INVALID_EMAIL', emailErr);
    final pwErr = AuthRules.passwordError(password);
    if (pwErr != null) throw AuthException('WEAK_PASSWORD', pwErr);
    if (_emailUsers.containsKey(e)) throw const AuthException('EMAIL_TAKEN', '이미 가입된 이메일이에요');
    final id = 'u${_seq++}';
    _emailUsers[e] = (password: password, userId: id, onboardingDone: false);
    return _session(AuthProvider.email, id, email: e);
  }

  @override
  Future<AuthSession> signInWithEmail({required String email, required String password}) async {
    await Future<void>.delayed(delay);
    final e = AuthRules.normalizeEmail(email);
    final u = _emailUsers[e];
    if (u == null || u.password != password) {
      throw const AuthException('INVALID_CREDENTIALS', '이메일 또는 비밀번호가 맞지 않아요');
    }
    return _session(AuthProvider.email, u.userId, email: e, onboardingDone: u.onboardingDone);
  }

  @override
  Future<AuthSession> signInWithProvider(AuthProvider provider) async {
    await Future<void>.delayed(delay);
    return _session(provider, 'social-${provider.name}', onboardingDone: _socialOnboarded[provider] ?? false);
  }

  @override
  Future<void> completeOnboarding(AuthSession session) async {
    if (session.provider == AuthProvider.email && session.email != null) {
      final u = _emailUsers[session.email!];
      if (u != null) _emailUsers[session.email!] = (password: u.password, userId: u.userId, onboardingDone: true);
    } else {
      _socialOnboarded[session.provider] = true;
    }
  }

  @override
  Future<void> signOut(AuthSession session) async {}

  @override
  Future<void> withdraw(AuthSession session) async {
    await Future<void>.delayed(delay);
    if (session.provider == AuthProvider.email) {
      _emailUsers.remove(session.email);
    } else {
      _socialOnboarded.remove(session.provider);
    }
  }

  @override
  Future<void> forgetSavedLogin() async {}
}

/// 탈퇴를 누른 결과. 실패(다시 시도할 수 있음)는 [AuthException]으로 온다.
enum WithdrawResult {
  /// 서버가 탈퇴를 받아들였다.
  done,

  /// 로그인이 풀려 탈퇴가 됐는지 알 수 없다 (응답을 못 받고 다시 누른 경우도 여기로 온다).
  loginLost,
}

/// 현재 로그인 상태. 화면은 `AuthScope.of(context)`로 쓴다.
class AuthController extends ChangeNotifier {
  AuthController(this.service, {this.onSignedOut, this.onWithdrawn, LoginPrefsStore? prefsStore})
      : prefsStore = prefsStore ?? MemoryLoginPrefsStore();

  final AuthService service;

  /// 최근 로그인 · 아이디 저장 · 자동 로그인 (기획 2026-10-29-로그인-편의).
  final LoginPrefsStore prefsStore;
  LoginPrefs prefs = const LoginPrefs();

  /// 로그아웃하면 (앱이 게임 상태를 비운다).
  final VoidCallback? onSignedOut;

  /// 탈퇴가 끝나면 (앱이 휴대폰에 남은 그 계정의 기록을 지운다).
  final Future<void> Function(AuthSession session)? onWithdrawn;

  AuthSession? session;
  bool busy = false;

  /// 저장된 로그인 복원이 끝났는지 (끝나기 전엔 로그인 화면 대신 빈 화면).
  bool ready = false;

  Future<T> _run<T>(Future<T> Function() f) async {
    busy = true;
    notifyListeners();
    try {
      return await f();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> restore() async {
    try {
      prefs = await prefsStore.read();
    } catch (_) {
      // 저장소를 못 읽으면(웹 개인 창 등) 기본값
    }
    try {
      if (prefs.autoLogin) {
        session = await service.restore();
      } else {
        await service.forgetSavedLogin();
      }
    } catch (_) {
      session = null;
    }
    ready = true;
    notifyListeners();
  }

  Future<AuthSession> signUpWithEmail(String email, String password) =>
      _run(() async => _signedIn(await service.signUpWithEmail(email: email, password: password)));

  Future<AuthSession> signInWithEmail(String email, String password) =>
      _run(() async => _signedIn(await service.signInWithEmail(email: email, password: password)));

  Future<AuthSession> signInWithProvider(AuthProvider p) =>
      _run(() async => _signedIn(await service.signInWithProvider(p)));

  /// 로그인 성공: 최근 수단을 남기고, 아이디 저장이 켜져 있으면 이메일도 남긴다.
  Future<AuthSession> _signedIn(AuthSession s) async {
    session = s;
    final email = s.provider == AuthProvider.email ? s.email : null;
    await _savePrefs(LoginPrefs(
      lastProvider: s.provider,
      savedEmail: prefs.rememberEmail ? (email ?? prefs.savedEmail) : null,
      rememberEmail: prefs.rememberEmail,
      autoLogin: prefs.autoLogin,
    ));
    return s;
  }

  Future<void> setAutoLogin(bool on) => _savePrefs(LoginPrefs(
        lastProvider: prefs.lastProvider,
        savedEmail: prefs.savedEmail,
        rememberEmail: prefs.rememberEmail,
        autoLogin: on,
      ));

  /// 끄면 저장된 이메일도 지운다.
  Future<void> setRememberEmail(bool on) => _savePrefs(LoginPrefs(
        lastProvider: prefs.lastProvider,
        savedEmail: on ? prefs.savedEmail : null,
        rememberEmail: on,
        autoLogin: prefs.autoLogin,
      ));

  Future<void> _savePrefs(LoginPrefs p) async {
    prefs = p;
    notifyListeners();
    try {
      await prefsStore.write(p);
    } catch (_) {
      // 저장에 실패해도 이번 실행에서는 그대로 쓴다
    }
  }

  Future<void> completeOnboarding() async {
    final s = session;
    if (s == null || s.onboardingDone) return;
    await service.completeOnboarding(s);
    session = s.copyWith(onboardingDone: true);
    notifyListeners();
  }

  Future<void> signOut() async {
    final s = session;
    if (s != null) await service.signOut(s);
    _leave();
  }

  /// 회원 탈퇴 (기획 2026-12-29-회원-탈퇴). **서버가 받아들인 뒤에만** 휴대폰의 기록을 지운다.
  /// 실패하면 [AuthException]이 그대로 나가고 로그인 · 기록은 바뀌지 않는다.
  Future<WithdrawResult> withdraw() async {
    final s = session;
    if (s == null) return WithdrawResult.loginLost;
    try {
      await service.withdraw(s);
    } on AuthException catch (e) {
      if (e.code != 'INVALID_TOKEN') rethrow;
      // 이미 탈퇴됐는지(앞 응답을 못 받음) 그냥 풀린 건지 알 수 없다 → 로그인만 지우고 기록은 남긴다
      try {
        await service.forgetSavedLogin();
      } catch (_) {}
      _leave();
      return WithdrawResult.loginLost;
    }
    // 화면을 먼저 닫고 지운다 (열려 있는 화면이 지운 기록을 다시 저장하지 않게)
    _leave();
    try {
      await onWithdrawn?.call(s);
    } catch (_) {}
    await _savePrefs(LoginPrefs(
      savedEmail: prefs.savedEmail == s.email ? null : prefs.savedEmail,
      rememberEmail: prefs.rememberEmail,
      autoLogin: prefs.autoLogin,
    ));
    return WithdrawResult.done;
  }

  void _leave() {
    session = null;
    notifyListeners();
    onSignedOut?.call();
  }
}

class AuthScope extends InheritedNotifier<AuthController> {
  const AuthScope({super.key, required AuthController super.notifier, required super.child});

  static AuthController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AuthScope>();
    assert(scope != null, 'AuthScope가 위젯 트리에 없습니다.');
    return scope!.notifier!;
  }

  /// 셸 · 온보딩 단독 테스트처럼 AuthScope가 없을 수도 있는 곳에서.
  static AuthController? maybeRead(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AuthScope>()?.notifier;
}
