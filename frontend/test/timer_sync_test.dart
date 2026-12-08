import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:habit_monster/core/api/api_client.dart';
import 'package:habit_monster/core/api/api_exception.dart';
import 'package:habit_monster/core/state/game_state.dart';
import 'package:habit_monster/core/state/http_game_repository.dart';
import 'package:habit_monster/core/state/study_timer.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// 공부 타이머 → 서버 타이머 (API 명세 9장, 버그 체크리스트 2026-12-07의 6).
class _Remote implements TimerRemote {
  final calls = <String>[];
  Completer<void>? hold; // 느린 서버
  bool fail = false;
  int _id = 0;

  Future<void> _do(String c) async {
    if (hold != null) await hold!.future;
    if (fail) throw ApiException.network;
    calls.add(c);
  }

  @override
  Future<int> startTimer(String habitId) async {
    await _do('start $habitId');
    return ++_id;
  }

  @override
  Future<void> pauseTimer(int id) => _do('pause $id');
  @override
  Future<void> resumeTimer(int id) => _do('resume $id');
  @override
  Future<void> stopTimer(int id, int focusMinutes) => _do('stop $id $focusMinutes');
}

class _Tokens implements TokenSource {
  @override
  String? accessToken = 'access';
  @override
  Future<void> refreshOnce() async {}
}

void main() {
  var now = DateTime(2026, 12, 7, 10);
  StudyTimer timer(_Remote r, {StudyTimerStore? store}) => StudyTimer(store: store, clock: () => now)
    ..free = true
    ..remote = r;

  setUp(() => now = DateTime(2026, 12, 7, 10));

  test('시작 · 일시정지 · 이어서 · 끝내기를 순서대로 보내고, 끝낼 땐 집중한 분만', () async {
    final r = _Remote()..hold = Completer<void>(); // 시작 응답이 늦어도
    final t = timer(r);
    t.start('101');
    now = now.add(const Duration(minutes: 3));
    t.pause();
    now = now.add(const Duration(minutes: 10));
    t.resume();
    now = now.add(const Duration(minutes: 2));
    t.stop();
    r.hold!.complete();
    await t.synced;
    expect(r.calls, ['start 101', 'pause 1', 'resume 1', 'stop 1 5']);
    expect(t.serverTimerId, isNull);
  });

  test('서버가 실패해도 앱 타이머는 돌고, 실패를 알린다', () async {
    final r = _Remote()..fail = true;
    var failed = 0;
    final t = timer(r)..onRemoteFail = () => failed++;
    t.start('101');
    await t.synced;
    expect(t.running, isTrue);
    expect(failed, 1);
    r.fail = false;
    t.stop(); // 서버에 만든 타이머가 없으니 보낼 것도 없다
    await t.synced;
    expect(r.calls, isEmpty);
  });

  test('앱을 껐다 켜도 서버 타이머 번호가 남아 끝낼 수 있다', () async {
    final store = MemoryStudyTimerStore();
    final r = _Remote();
    final a = timer(r, store: store)..start('101');
    await a.synced;
    final b = StudyTimer(store: store, clock: () => now)..remote = r;
    await b.restore();
    now = now.add(const Duration(minutes: 4));
    b.stop();
    await b.synced;
    expect(r.calls, ['start 101', 'stop 1 4']);
  });

  test('서버에 남은 옛 타이머(409)는 0분으로 끝내고 새로 시작한다', () async {
    final sent = <String>[];
    var first = true;
    http.Response json(Object body, int status) =>
        http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});
    final repo = HttpGameRepository(
      GameState.empty(),
      ApiClient(
        baseUrl: 'http://x/api/v1',
        tokens: _Tokens(),
        retryDelay: Duration.zero,
        client: MockClient((req) async {
          sent.add('${req.method} ${req.url.path.split('/v1').last} ${req.body}');
          if (req.method == 'POST' && first) {
            first = false;
            return json({'code': 'TIMER_ALREADY_RUNNING', 'message': 'x', 'timerId': 7}, 409);
          }
          return req.method == 'POST' ? json({'timerId': 9}, 201) : json({'timerId': 7, 'status': 'STOPPED'}, 200);
        }),
      ),
    );
    expect(await repo.startTimer('101'), 9);
    expect(sent.length, 3);
    expect(sent[1], startsWith('PATCH /timers/7 '));
    expect(sent[1], contains('"focusMinutes":0'));
    expect(sent[2], startsWith('POST /timers '));
  });
}
