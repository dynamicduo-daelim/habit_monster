import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/results.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../constants/economy.dart';
import 'game_repository.dart';
import 'game_state.dart';
import 'habit_history.dart';
import 'study_timer.dart';
import 'surprise_seen.dart';

/// 서버 API로 동작하는 [GameRepository] (`API_BASE_URL`을 주고 빌드했을 때).
///
/// 서버가 규칙을 계산하고, 이 클래스는 응답을 [GameState]의 `apply…` 메서드로 옮긴다.
/// 11-16에 마지막으로 앱 안에만 있던 습관 추가 · 그만두기를 서버로 옮겨, 이제 모든 동작이 서버를 부른다
/// (전엔 서버 API가 없는 동작을 `LocalGameRepository`에 넘겼다 — 남은 일은 `frontend/서버연동-메모.md`).
///
/// 서버 id ↔ 앱 모델 (결정 D2 · D-38):
/// - 몬스터 `uid` = 서버 `userMonsterId` 문자열, 종 = `imageKey`(= 종 코드 = 앱 종 id)
/// - 습관 `id` = 서버 `habitId` 문자열, 측정 항목 = `GET /measure-types`의 (카테고리, 순서) ↔ `measureTypeId`
/// - 아이템 = [Catalog.itemByServerCode]
class HttpGameRepository implements GameRepository, TimerRemote {
  HttpGameRepository(this.state, this.api, {HabitHistoryStore? history}) : history = history ?? SecureHabitHistory();

  final GameState state;
  final ApiClient api;

  /// 습관별 날짜 기록 (기기 안, 12-08) — 서버 통계에 습관별 7일이 생기기 전까지.
  final HabitHistoryStore history;

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 오늘 체크 결과를 기기 기록에 남긴다 (체크인 · 다시 체크 · 불러오기 뒤). 기록이 없으면 그대로.
  Future<void> _rememberToday() async {
    final day = <String, bool>{
      for (final h in state.habits)
        if (state.doneToday(h) case final done?) h.id: done,
    };
    if (day.isEmpty) return;
    await history.remember(_businessDate ?? _dateKey(DateTime.now()), day);
  }

  static const _periodCodes = ['D7', 'D30', 'D100'];

  /// 측정 항목 id → (카테고리, 카테고리 안 순서). 앱 [Habit.measureIndex]가 그 순서다. 한 번 받아 두고 계속 쓴다.
  Map<int, (String, int)>? _measures;

  /// 마지막으로 불러온 업무 날짜. 앱이 다른 날짜로 돌아오면 다시 불러온다.
  String? _businessDate;

  Future<Map<int, (String, int)>> _measureTable() async {
    final cached = _measures;
    if (cached != null) return cached;
    final groups = (await api.get('/measure-types') as List).cast<Map<String, dynamic>>();
    final table = <int, (String, int)>{};
    for (final g in groups) {
      final types = (g['measureTypes'] as List).cast<Map<String, dynamic>>();
      for (var i = 0; i < types.length; i++) {
        table[types[i]['id'] as int] = (g['categoryCode'] as String, i);
      }
    }
    return _measures = table;
  }

  int _measureTypeId(Map<int, (String, int)> table, Habit h) =>
      table.entries.firstWhere((e) => e.value == (h.categoryId, h.measureIndex)).key;

  // ---------- 조회 (3-2) ----------

  /// 홈을 그릴 데이터를 모두 불러온다: 상단 바 · 오늘 요약 · 연 카테고리 · 몬스터 · 가방 · 습관 · 오늘 체크인 대상(선택지).
  /// 몬스터 목록엔 호감도 · 경험치가 없어서 마리마다 상세(`GET /monsters/{id}`)를 같이 부른다 (명세 그대로).
  @override
  Future<void> load() async {
    state.serverGifts = true; // 선물함 점은 서버의 hasGift로 (명세 v10)
    final levels = _loadCategoryExp(); // 아래 요청들과 같이 보낸다
    final r = await Future.wait([
      api.get('/me/status'),
      api.get('/me/today'),
      api.get('/categories'),
      api.get('/monsters'),
      api.get('/inventory'),
      api.get('/habits'),
      _measureTable(),
      api.get('/checkins/today'),
      api.get('/dex'),
      for (final c in Catalog.categories) api.get('/dex/categories/${c.id}'),
    ]);
    final categoryExp = await levels;
    final status = r[0] as Map<String, dynamic>;
    final today = r[1] as Map<String, dynamic>;
    final list = (r[3] as List).cast<Map<String, dynamic>>().where((m) => _knownSpecies(m['imageKey'])).toList();
    final details =
        (await Future.wait(list.map((m) => api.get('/monsters/${m['userMonsterId']}')))).cast<Map<String, dynamic>>();
    final measures = r[6] as Map<int, (String, int)>;

    final items = ((r[4] as Map<String, dynamic>)['items'] as List).cast<Map<String, dynamic>>();
    final potions = <String, int>{};
    for (final it in items) {
      final item = Catalog.itemByServerCode(it['itemCode'] as String);
      if (item != null && item.id != Catalog.seongsilBall.id) potions[item.id] = it['quantity'] as int;
    }

    state
      ..applyStatus(
        gold: status['gold'] as int,
        balls: status['ballCount'] as int,
        currentStreak: status['currentStreak'] as int,
        checkedInToday: status['checkedInToday'] as bool,
        exploreRemaining: status['exploreRemaining'] as int,
        dayCount: status['dayCount'] as int,
      )
      ..serverHasGift = status['hasGift'] as bool? ?? false
      ..applyCategories([
        for (final c in (r[2] as List).cast<Map<String, dynamic>>())
          if (c['opened'] == true) c['code'] as String,
      ])
      ..categoryPoints.addAll(categoryExp)
      ..applyMonsters(
        [for (final d in details) _monster(d)],
        partnerUid: list.where((m) => m['isPartner'] == true).map((m) => '${m['userMonsterId']}').firstOrNull,
      )
      ..applyPotions(potions)
      ..applyHabits([
        for (final h in (r[5] as List).cast<Map<String, dynamic>>())
          if (measures.containsKey(h['measureTypeId'])) _habit(h, measures),
      ])
      ..applyDex(
        seen: {
          for (final m in _dexMonsters(r.skip(9)))
            if (m['status'] != 'UNKNOWN') m['imageKey'] as String
        },
        owned: {
          for (final m in _dexMonsters(r.skip(9)))
            if (m['status'] == 'OWNED') m['imageKey'] as String
        },
        tickets: ((r[8] as Map<String, dynamic>)['slot'] as Map<String, dynamic>)['availableTickets'] as int,
      );
    if (today['checkedIn'] == true) {
      final hs = (today['habits'] as List).cast<Map<String, dynamic>>();
      state.applyToday(
        values: {for (final h in hs) '${h['habitId']}': (h['rewardedValue'] as num).toDouble()},
        scores: {for (final h in hs) '${h['habitId']}': h['rewardedScore'] as int},
        counted: {
          for (final h in hs)
            if (h['counted'] == true) '${h['habitId']}'
        },
      );
    }
    _applyBoard(r[7] as Map<String, dynamic>);
    _businessDate = status['businessDate'] as String;
    state.markLoaded();
  }

  /// 연 카테고리의 누적 경험치 (#48). 레벨을 주는 조회가 `GET /stats`뿐이라 도감 레벨도 여기서 가져온다.
  /// 이것만 실패하면 홈은 열어야 하므로 빈 값 — 알고 있던 레벨이 그대로 남는다.
  Future<Map<String, int>> _loadCategoryExp() async {
    try {
      final res = await api.get('/stats') as Map<String, dynamic>;
      return {
        for (final c in (res['categories'] as List).cast<Map<String, dynamic>>())
          if (c['opened'] == true) c['code'] as String: _expTotal(c['level'] as int, c['expInLevel'] as int),
      };
    } on ApiException {
      return const {};
    }
  }

  /// `GET /checkins/today`: 체크인할 습관(탭 순서) · 선택지, 제출 후면 다시 체크까지 반영한 최신 값.
  void _applyBoard(Map<String, dynamic> board) {
    final hs = [
      for (final t in (board['tabs'] as List).cast<Map<String, dynamic>>())
        ...(t['habits'] as List).cast<Map<String, dynamic>>(),
    ];
    state.applyCheckinBoard(
      ids: [for (final h in hs) '${h['habitId']}'],
      options: {
        for (final h in hs) '${h['habitId']}': [for (final o in h['options'] as List) (o as num).toDouble()],
      },
      latest: {
        for (final h in hs)
          if (h['previousValue'] != null) '${h['habitId']}': (h['previousValue'] as num).toDouble(),
      },
    );
  }

  static bool _knownSpecies(Object? code) => Catalog.species.any((s) => s.id == code);

  /// `GET /dex/categories/{code}` 응답들의 종 (그림 이름 = 앱 종 id, D1). 앱에 그림이 없는 종은 뺀다.
  static Iterable<Map<String, dynamic>> _dexMonsters(Iterable<Object?> responses) => [
        for (final res in responses.cast<Map<String, dynamic>>())
          for (final m in (res['monsters'] as List).cast<Map<String, dynamic>>())
            if (_knownSpecies(m['imageKey'])) m,
      ];

  static OwnedMonster _monster(Map<String, dynamic> d) {
    final actions = d['todayActions'] as Map<String, dynamic>;
    return OwnedMonster(
      uid: '${d['userMonsterId']}',
      speciesId: d['imageKey'] as String,
      level: d['level'] as int,
      exp: d['expInLevel'] as int,
      affection: d['affection'] as int,
      inField: d['location'] == 'FIELD',
      pettedToday: actions['pet'] as bool,
      playedToday: actions['play'] as bool,
      draggedToday: actions['drag'] as bool? ?? false,
      // 오늘 쿠키를 먹었는지 (#41) — 서버가 아직 안 주면 false, 그때는 줄 때 409를 받아 표시한다
      fedToday: actions['feed'] as bool? ?? false,
    );
  }

  static Habit _habit(Map<String, dynamic> h, Map<int, (String, int)> measures) {
    final (category, index) = measures[h['measureTypeId']]!;
    return Habit(
      id: '${h['habitId']}',
      name: h['name'] as String? ?? '',
      categoryId: category,
      measureIndex: index,
      target: (h['dailyTarget'] as num).toDouble(),
      periodIndex: _periodCodes.indexOf(h['periodCode'] as String).clamp(0, _periodCodes.length - 1),
    );
  }

  // ---------- 출석 · 온보딩 (3-1) ----------

  /// 오늘 출석. 앱이 다른 업무 날짜로 돌아왔으면(자정을 넘겨 다시 열었으면) 오늘 데이터를 다시 불러온다.
  @override
  Future<bool> attend() async {
    final res = await api.send('POST', '/me/attendance') as Map<String, dynamic>;
    if (_businessDate != null && res['date'] != _businessDate) await load();
    state.applyAttendance(currentStreak: res['currentStreak'] as int);
    return res['alreadyAttended'] != true;
  }

  /// 온보딩 일괄 제출 (`POST /onboarding`, 중복 방지 키). 서버가 스타터 · 대화 상대 · 습관을 만들고,
  /// 끝나면 [load]로 서버 상태를 그대로 받아 온다. 1단계에서 고른 첫 파트너는 `partnerCategory`로 보낸다 (결정 D-36).
  @override
  Future<void> completeOnboarding({
    required List<String> picked,
    required List<Habit> habits,
    String? starterCategory,
  }) async {
    final table = await _measureTable();
    await api.send('POST', '/onboarding', idempotent: true, body: {
      'categories': picked,
      if (starterCategory != null) 'partnerCategory': starterCategory,
      'habits': [
        for (final h in habits)
          {
            'categoryCode': h.categoryId,
            'measureTypeId': _measureTypeId(table, h),
            'name': h.name,
            'dailyTarget': h.target,
            'periodCode': _periodCodes[h.periodIndex],
          },
      ],
      'goals': [], // 목표 기능은 앱에서 없앴다 (2026-11-25). 서버 명세가 필드를 받으므로 빈 목록으로 보낸다.
    });
    await load();
  }

  // ---------- 체크인 (3-3) ----------

  /// 오늘 체크인 첫 제출 (`POST /checkins/today`, 중복 방지 키). 점수 · 반영 습관 · 골드 · 레벨 · 탐색 횟수는 서버가 정한다.
  /// [answers]: 습관 id → 값 (0 = "못 했어"). 값은 챗봇이 이미 서버 선택지로 맞춰 둔 것 ([GameState.recordableValue]).
  @override
  Future<DailyCheckinResult?> confirmCheckin(Map<String, double> answers) async {
    if (answers.isEmpty) return null;
    final res = await api.send('POST', '/checkins/today', idempotent: true, body: _checkinBody(answers))
        as Map<String, dynamic>;
    final hs = (res['habits'] as List).cast<Map<String, dynamic>>();
    final categories = (res['categoryExp'] as List).cast<Map<String, dynamic>>();
    final scores = {for (final h in hs) '${h['habitId']}': h['score'] as int};
    final counted = {
      for (final h in hs)
        if (h['counted'] == true) '${h['habitId']}'
    };
    state.applyCheckinResult(
      gold: res['gold'] as int,
      values: {for (final h in hs) '${h['habitId']}': answers['${h['habitId']}'] ?? 0},
      scores: scores,
      counted: counted,
      exploreTotal: res['exploreTotal'] as int,
      categoryExp: {
        for (final c in categories)
          c['categoryCode'] as String: _expTotal(c['levelAfter'] as int, c['expInLevel'] as int),
      },
    );
    _rememberToday();
    return DailyCheckinResult(
      scores: [
        for (final h in hs)
          if (_habitById('${h['habitId']}') case final habit?)
            HabitScore(
              habit: habit,
              value: answers[habit.id] ?? 0,
              score: scores[habit.id]!,
              counted: counted.contains(habit.id),
            ),
      ],
      goldEarned: res['goldEarned'] as int,
      levelUps: {
        for (final c in categories)
          if ((c['levelAfter'] as int) > (c['levelBefore'] as int)) c['categoryCode'] as String: c['levelAfter'] as int,
      },
      exploreCount: res['exploreTotal'] as int,
      periodBonusGold: (res['goldBreakdown'] as Map<String, dynamic>)['periodBonus'] as int,
    );
  }

  /// 다시 체크 (`PUT /checkins/today`). 최신 값 · 점수만 바뀌고 보상은 첫 제출 그대로라 `goldEarned`는 0.
  @override
  Future<DailyCheckinResult?> resubmitCheckin(Map<String, double> answers) async {
    if (answers.isEmpty) return null;
    final res =
        await api.send('PUT', '/checkins/today', idempotent: true, body: _checkinBody(answers)) as Map<String, dynamic>;
    final hs = (res['habits'] as List).cast<Map<String, dynamic>>();
    final values = {for (final h in hs) '${h['habitId']}': (h['value'] as num).toDouble()};
    final scores = {for (final h in hs) '${h['habitId']}': h['score'] as int};
    state.applyRecheck(values: values, scores: scores);
    _rememberToday();
    return DailyCheckinResult(
      scores: [
        for (final h in hs)
          if (_habitById('${h['habitId']}') case final habit?)
            HabitScore(
              habit: habit,
              value: values[habit.id]!,
              score: scores[habit.id]!,
              counted: state.countedToday.contains(habit.id),
            ),
      ],
      goldEarned: 0,
      levelUps: const {},
      exploreCount: 0,
    );
  }

  /// 체크인 본문: 화면을 연 업무 날짜 + 습관마다 했는지 · 값. 서버가 정한 대상 순서대로 보낸다.
  /// `POST /checkins/today/interpret` (제안 docs/제안/2026-10-30-AI챗봇-API.md). 하루 한도를 넘으면(429) null → 버튼으로.
  @override
  Future<InterpretResult?> interpret({
    required String message,
    required List<(String, String)> history,
    required Map<String, double> draft,
    String? askingHabitId,
    Set<String> askedAgainHabitIds = const {},
  }) async {
    final Map<String, dynamic> res;
    try {
      res = await api.send('POST', '/checkins/today/interpret', body: {
        'businessDate': _businessDate,
        'message': message,
        'history': [
          for (final (role, text) in history) {'role': role, 'text': text},
        ],
        'draft': [
          for (final e in draft.entries) {'habitId': int.parse(e.key), 'done': e.value > 0, 'value': e.value},
        ],
        'askingHabitId': askingHabitId == null ? null : int.parse(askingHabitId),
        'askedAgainHabitIds': [for (final id in askedAgainHabitIds) int.parse(id)],
      }) as Map<String, dynamic>;
    } on ApiException catch (e) {
      if (e.code == 'AI_RATE_LIMITED') return null;
      rethrow;
    }
    final ask = res['askAgain'] as Map<String, dynamic>?;
    return InterpretResult(
      reply: res['reply'] as String,
      answers: {
        for (final a in (res['answers'] as List).cast<Map<String, dynamic>>())
          '${a['habitId']}': a['done'] == true ? (a['value'] as num).toDouble() : 0,
      },
      askAgainHabitId: ask == null ? null : '${ask['habitId']}',
      askAgainQuestion: ask?['question'] as String?,
      safety: res['safety'] == true,
      fromAi: res['source'] == 'LLM',
    );
  }

  /// `POST /chat/talk` (기획 2026-11-15-몬스터-대화 B). 하루 한도(해석과 함께 60번)를 넘으면(429) `limited`.
  /// 그 밖의 서버 오류는 그대로 올려 몬스터 말풍선으로 보인다 (예: 날짜가 바뀌었어요).
  @override
  Future<TalkResult?> chatTalk({required String message, required List<(String, String)> history}) async {
    final Map<String, dynamic> res;
    try {
      res = await api.send('POST', '/chat/talk', body: {
        'businessDate': _businessDate,
        'message': message,
        'history': [
          for (final (role, text) in history) {'role': role, 'text': text},
        ],
      }) as Map<String, dynamic>;
    } on ApiException catch (e) {
      if (e.code == 'AI_RATE_LIMITED') return const TalkResult(reply: '', fromAi: false, limited: true);
      rethrow;
    }
    return TalkResult(
      reply: res['reply'] as String,
      safety: res['safety'] == true,
      fromAi: res['source'] == 'LLM',
    );
  }

  /// `POST /checkins/today/dialogue` (본문 없음) → `line`. 같은 revision이면 서버가 저장된 대사를 그대로 준다.
  /// 제출 전(409 `CHECKIN_REQUIRED`) · 네트워크 · 응답 모양 등 **어떤 실패든 null** (대사는 보상과 상관없음).
  @override
  Future<String?> checkinDialogue() async {
    try {
      final res = await api.send('POST', '/checkins/today/dialogue') as Map<String, dynamic>;
      final line = res['line'];
      return line is String && line.trim().isNotEmpty ? line : null;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _checkinBody(Map<String, double> answers) => {
        'businessDate': _businessDate,
        'answers': [
          for (final e in answers.entries)
            {
              'habitId': int.parse(e.key),
              'done': e.value > 0,
              if (e.value > 0) 'value': e.value,
            },
        ],
      };

  Habit? _habitById(String id) => state.habits.where((h) => h.id == id).firstOrNull;

  /// 레벨 · 그 레벨에서 모은 경험치 → 누적 경험치 (레벨 L까지 10 × (1 + … + (L − 1)), [CategoryLevel.fromPoints]와 같은 공식).
  static int _expTotal(int level, int expInLevel) => 10 * level * (level - 1) ~/ 2 + expInLevel;

  // ---------- 탐색 · 포획 (3-4) ----------

  /// 탐색 1회 (`POST /explores`, 중복 방지 키). 꽝 · 가진 종(골드) · 안 가진 종(등장)은 서버가 정한다.
  /// 남은 등장이 있었으면 서버가 닫는다 (`skippedExploreId`) — 앱은 새 결과로 바꿔 보여 주기만 한다.
  @override
  Future<EncounterResult?> explore() async {
    if (state.encountersLeft <= 0) return null;
    final res = await api.send('POST', '/explores', idempotent: true, body: {'businessDate': _businessDate})
        as Map<String, dynamic>;
    final e = _encounter(res);
    state.applyExplore(
      gold: res['gold'] as int,
      exploreRemaining: res['exploreRemaining'] as int,
      seenSpeciesId: e.catchable ? e.species!.id : null,
    );
    return e;
  }

  /// 챗봇에 들어올 때 오늘 처리하지 않은 등장 (`GET /explores/pending`, 없으면 204).
  @override
  Future<EncounterResult?> pendingEncounter() async {
    final res = await api.get('/explores/pending') as Map<String, dynamic>?;
    if (res == null) return null;
    final e = _encounter(res);
    return e.catchable ? e : null;
  }

  /// 볼 던지기 (`POST /explores/{exploreId}/capture`, 중복 방지 키). 볼 1개를 쓰고 희귀도별 확률로 잡거나 놓친다.
  @override
  Future<CatchResult?> throwBall(EncounterResult encounter) async {
    final id = encounter.exploreId;
    final sp = encounter.species;
    if (id == null || sp == null || state.balls <= 0) return null;
    final res = await api.send('POST', '/explores/$id/capture', idempotent: true, body: {'businessDate': _businessDate})
        as Map<String, dynamic>;
    final m = res['monster'] as Map<String, dynamic>?;
    final caught = m == null
        ? null
        : OwnedMonster(uid: '${m['userMonsterId']}', speciesId: sp.id, inField: m['location'] == 'FIELD');
    state.applyCapture(balls: res['ballCount'] as int, caught: caught);
    return caught == null
        ? CatchResult(kind: CatchKind.escaped, species: sp)
        : CatchResult(kind: CatchKind.newMonster, species: sp, monster: caught, toField: caught.inField);
  }

  /// `POST /explores` · `GET /explores/pending` 응답 → [EncounterResult]. 앱이 모르는 종이면 꽝처럼 보여 준다.
  static EncounterResult _encounter(Map<String, dynamic> res) {
    final sp = res['species'] as Map<String, dynamic>?;
    final species = sp == null ? null : Catalog.species.where((s) => s.id == sp['imageKey']).firstOrNull;
    if (species == null) return EncounterResult(exploreId: '${res['exploreId']}');
    return EncounterResult(
      species: species,
      alreadyOwned: res['result'] == 'DUPLICATE',
      gold: res['goldAwarded'] as int,
      exploreId: '${res['exploreId']}',
      newlySeen: res['newlySeen'] as bool,
      captureRate: (sp!['captureRate'] as num?)?.toDouble(),
    );
  }

  // ---------- 성장 · 교감 (3-5) ----------

  /// 구매 (`POST /shop/purchases`, 중복 방지 키). 가격은 서버가 상점 가격으로 계산하고, 골드가 모자라면 422 `NOT_ENOUGH_GOLD`.
  @override
  Future<bool> buy(ShopItem item, {int count = 1}) async {
    if (count < 1) return false;
    final res = await api.send('POST', '/shop/purchases',
        idempotent: true, body: {'itemCode': Catalog.serverCodeOf(item), 'quantity': count}) as Map<String, dynamic>;
    state.applyPurchase(gold: res['gold'] as int, item: item, quantity: res['quantity'] as int);
    return true;
  }

  /// 물약 먹이기 (`POST /monsters/{id}/feed`, 중복 방지 키). 오른 레벨 수, 물약이 없으면 -1 (서버를 부르지 않음).
  @override
  Future<int> feed(OwnedMonster m, ShopItem potion) async {
    if ((state.inventory[potion.id] ?? 0) <= 0) return -1;
    final Map<String, dynamic> res;
    try {
      res = await api.send('POST', '/monsters/${m.uid}/feed',
          idempotent: true, body: {'itemCode': Catalog.serverCodeOf(potion)}) as Map<String, dynamic>;
    } on ApiException catch (e) {
      // 쿠키: 오늘 이미 먹었거나 호감도 가득이면 서버가 409 — 쿠키는 안 줄어든다. "오늘 먹음"으로 표시하고 안내 문구를 올린다.
      if (e.code == 'ALREADY_DONE_TODAY' && potion.isSnack) state.applyFeedRefused(m);
      rethrow;
    }
    state.applyFeed(m,
        potion: potion,
        expGained: res['expGained'] as int,
        levelAfter: res['levelAfter'] as int,
        remaining: res['remainingQuantity'] as int,
        affection: res['affection'] as int?); // 쿠키만 값이 있다 (물약은 null)
    return (res['levelAfter'] as int) - (res['levelBefore'] as int);
  }

  /// 쓰다듬기 (`POST /monsters/{id}/affection` PET). 오른 호감도.
  @override
  Future<int> pet(OwnedMonster m) => _affection(m, pet: true);

  /// 놀아주기 (`POST /monsters/{id}/affection` PLAY). 오른 호감도.
  @override
  Future<int> play(OwnedMonster m) => _affection(m, pet: false);

  /// 명세대로 중복 방지 키 없음. 오늘 이미 했으면 서버가 409 `ALREADY_DONE_TODAY` — 앱도 "오늘 한 것"으로 표시하고
  /// 오류를 그대로 올려 "오늘은 이미 했어요" 토스트가 뜨게 한다 (실패가 아니라 안내).
  Future<int> _affection(OwnedMonster m, {required bool pet}) async {
    try {
      final res = await api.send('POST', '/monsters/${m.uid}/affection', body: {'action': pet ? 'PET' : 'PLAY'})
          as Map<String, dynamic>;
      state.applyAffection(m, pet: pet, affection: res['affection'] as int);
      return res['gain'] as int;
    } on ApiException catch (e) {
      if (e.code == 'ALREADY_DONE_TODAY') state.applyAffection(m, pet: pet);
      rethrow;
    }
  }

  /// 필드에서 끌어 옮기기 (`POST /monsters/{id}/affection` DRAG, 명세 v7). 몬스터마다 하루 한 번 — 이미 받은 날은 보내지 않는다.
  @override
  Future<int> dragMonster(OwnedMonster m) async {
    if (m.draggedToday) return 0;
    final res = await api.send('POST', '/monsters/${m.uid}/affection', body: {'action': 'DRAG'}) as Map<String, dynamic>;
    state.applyDrag(m, affection: res['affection'] as int);
    return res['gain'] as int;
  }

  /// 가방에 넣기 · 꺼내기 (`PATCH /monsters/{id}/location`). 필드 1마리 넣기 · 꽉 찼을 때 꺼내기는 서버를 부르지 않고 false.
  @override
  Future<bool> moveMonster(OwnedMonster m, {required bool toField}) async {
    if (toField && state.fieldMonsters.length >= Economy.fieldCapacity) return false;
    if (!toField && state.fieldMonsters.length <= 1) return false;
    final res = await api.send('PATCH', '/monsters/${m.uid}/location', body: {'location': toField ? 'FIELD' : 'BAG'})
        as Map<String, dynamic>;
    state.applyLocation(m, inField: res['location'] == 'FIELD');
    return true;
  }

  /// 대화 상대 (`PUT /me/partner`). 가방에 있어도 된다.
  @override
  Future<void> setPartner(OwnedMonster m) async {
    final res = await api.send('PUT', '/me/partner', body: {'userMonsterId': int.parse(m.uid)}) as Map<String, dynamic>;
    state.applyPartner('${res['partnerMonsterId']}');
  }

  /// 말 걸기 (`GET /monsters/{id}/line`) — 호감도 단계에 맞는 서버 대사.
  @override
  Future<String?> talk(OwnedMonster m) async {
    final res = await api.get('/monsters/${m.uid}/line') as Map<String, dynamic>;
    return res['line'] as String?;
  }

  // ---------- 퀘스트 · 선물함 (명세 v10 10 · 11장) ----------

  /// 오늘 · 이번 주 퀘스트 (`GET /quests`) + 받지 않은 선물 (`GET /gifts`). 선물함을 열 때마다.
  @override
  Future<QuestBoard> loadQuests() async {
    final r = await Future.wait([api.get('/quests'), api.get('/gifts')]);
    final res = r[0] as Map<String, dynamic>;
    Quest one(Map<String, dynamic> q, {required bool weekly}) {
      final tm = q['targetMonster'] as Map<String, dynamic>?;
      return Quest(
        code: q['code'] as String,
        title: q['title'] as String,
        progress: q['progress'] as int,
        target: q['target'] as int,
        rewardGold: q['rewardGold'] as int,
        status: switch (q['status']) {
          'DONE' => QuestStatus.done,
          'LOCKED' => QuestStatus.locked,
          _ => QuestStatus.inProgress,
        },
        lockReason: q['lockReason'] as String?,
        weekly: weekly,
        targetMonsterId: tm == null ? null : '${tm['monsterId']}',
        targetMonsterName: tm?['name'] as String?,
      );
    }

    List<Quest> parse(String key, {required bool weekly}) => [
          for (final q in ((res[key] as List?) ?? const []).cast<Map<String, dynamic>>()) one(q, weekly: weekly),
        ];
    final sur = res['surprise'] as Map<String, dynamic>?;
    final surprise = sur == null ? null : one(sur, weekly: false);
    state.applySurprise(surprise, seen: surprise != null && await SurpriseSeen.isSeen(surprise.code));
    final gifts = [
      for (final g in (((r[1] as Map<String, dynamic>)['gifts'] as List?) ?? const []).cast<Map<String, dynamic>>())
        Gift(
          id: '${g['id']}',
          title: g['title'] as String,
          gold: g['gold'] as int? ?? 0,
          weekly: g['source'] == 'QUEST_WEEKLY',
          itemName: g['itemName'] as String?,
          quantity: g['quantity'] as int? ?? 0,
        ),
    ];
    state.applyHasGift(gifts.isNotEmpty);
    return QuestBoard(
      enabled: res['enabled'] as bool? ?? true,
      daily: parse('daily', weekly: false),
      weekly: parse('weekly', weekly: true),
      gifts: gifts,
      surprise: surprise,
    );
  }

  /// 선물 받기 (`POST /gifts/{id}/claim`, 중복 방지 키). 409 `GIFT_ALREADY_CLAIMED`는 "이미 받은 선물이에요"로 올리고,
  /// 화면이 목록을 다시 불러온다.
  @override
  Future<int> claimGift(Gift g) async {
    try {
      final res = await api.send('POST', '/gifts/${g.id}/claim', idempotent: true) as Map<String, dynamic>;
      return _applyClaim(res);
    } on ApiException catch (e) {
      if (e.code == 'GIFT_ALREADY_CLAIMED') throw ApiException(e.code, '이미 받은 선물이에요', status: e.status);
      rethrow;
    }
  }

  /// 모두 받기 (`POST /gifts/claim-all`, 중복 방지 키). 받을 게 없으면 200 `claimedCount: 0`.
  @override
  Future<int> claimAllGifts() async {
    final res = await api.send('POST', '/gifts/claim-all', idempotent: true) as Map<String, dynamic>;
    state.applyHasGift(false);
    return _applyClaim(res);
  }

  int _applyClaim(Map<String, dynamic> res) {
    state.applyGiftClaim(gold: res['gold'] as int, balls: res['ballCount'] as int);
    return res['goldReceived'] as int? ?? 0;
  }

  // ---------- 통계 (4-4) ----------

  /// 통계 (`GET /stats`). 경험치는 B2 이름 `expRequired`(최대 레벨이면 null → 앱은 0).
  @override
  Future<StatsData> loadStats() async {
    final res = await api.get('/stats') as Map<String, dynamic>;
    final attendance = res['attendance'] as Map<String, dynamic>;
    final sincerity = res['sincerity'] as Map<String, dynamic>;
    return StatsData(
      currentStreak: attendance['currentStreak'] as int,
      longestStreak: attendance['longestStreak'] as int,
      last14Days: [
        for (final d in (attendance['last14Days'] as List).cast<Map<String, dynamic>>()) d['attended'] as bool,
      ],
      last7Days: [
        for (final d in (sincerity['last7Days'] as List).cast<Map<String, dynamic>>())
          (weekdayLabel(DateTime.parse(d['date'] as String)), d['rate'] as int?),
      ],
      averageRate: sincerity['averageRate'] as int?,
      categories: {
        for (final c in (res['categories'] as List).cast<Map<String, dynamic>>())
          if (c['opened'] == true)
            c['code'] as String:
                CategoryLevel(c['level'] as int, c['expInLevel'] as int, c['expRequired'] as int? ?? 0),
      },
      habits: res['habits'] is List ? _habitWeeksFromServer(res['habits'] as List) : await _habitWeeksFromDevice(),
    );
  }

  /// 습관별 최근 7일 — 명세에 아직 없음 (제안 docs/제안/2026-12-08-통계-습관별-7일.md). 서버가 주면 그 값.
  List<HabitWeek> _habitWeeksFromServer(List raw) => [
        for (final h in raw.cast<Map<String, dynamic>>())
          HabitWeek(
            habitId: '${h['habitId']}',
            name: h['name'] as String,
            categoryId: h['categoryCode'] as String,
            days: [for (final d in (h['last7Days'] as List).cast<Map<String, dynamic>>()) d['done'] as bool?],
          ),
      ];

  /// 서버가 아직 안 주면: 기기에 쌓인 기록(앱을 쓴 날만) + 오늘. 기록 없는 날은 null.
  Future<List<HabitWeek>> _habitWeeksFromDevice() async {
    await _rememberToday();
    final days = await history.read();
    final today = _businessDate != null ? DateTime.parse(_businessDate!) : DateTime.now();
    final keys = [for (var i = 6; i >= 0; i--) _dateKey(today.subtract(Duration(days: i)))];
    return [
      for (final h in state.habits)
        HabitWeek(habitId: h.id, name: h.name, categoryId: h.categoryId, days: [for (final k in keys) days[k]?[h.id]]),
    ];
  }

  // ---------- 아직 앱 안에서 계산 (서버에 저장되지 않음) ----------

  /// 카테고리 열기 (`POST /categories/{code}/unlock`, 중복 방지 키, 4-3). 해금권이 없거나 이미 연 길이면 서버를 부르지 않고 false.
  /// 시작 몬스터는 서버가 정한 자리(필드가 꽉 찼으면 가방)로 온다.
  // ---------- 습관 타이머 (API 명세 9장) ----------

  /// 앱의 타이머는 하나뿐이라, 서버에 걸려 있는 다른 타이머는 지난번에 못 끝낸 것이다 → 0분으로 끝내고 다시 한다.
  Future<T> _clearingLeftover<T>(Future<T> Function() op) async {
    try {
      return await op();
    } on ApiException catch (e) {
      final left = e.timerId;
      if (e.code != 'TIMER_ALREADY_RUNNING' || left == null) rethrow;
      await stopTimer(left, 0);
      return op();
    }
  }

  Future<dynamic> _patchTimer(int id, String action, [int? focusMinutes]) => api.send('PATCH', '/timers/$id',
      idempotent: true, body: {'action': action, if (focusMinutes != null) 'focusMinutes': focusMinutes});

  @override
  Future<int> startTimer(String habitId) => _clearingLeftover(() async {
        final res = await api.send('POST', '/timers',
            idempotent: true, body: {'businessDate': _businessDate, 'habitId': int.parse(habitId)}) as Map<String, dynamic>;
        return res['timerId'] as int;
      });

  @override
  Future<void> pauseTimer(int id) => _patchTimer(id, 'PAUSE');

  @override
  Future<void> resumeTimer(int id) => _clearingLeftover(() => _patchTimer(id, 'RESUME'));

  @override
  Future<void> stopTimer(int id, int focusMinutes) async {
    try {
      await _patchTimer(id, 'STOP', focusMinutes);
    } on ApiException catch (e) {
      if (e.code != 'TIMER_NOT_RUNNING') rethrow; // 서버가 이미 끝낸 것(최대 시간 등)은 괜찮다
    }
  }

  @override
  Future<bool> openCategory(String categoryId) async {
    if (!state.canOpenCategory || state.pickedCategories.contains(categoryId)) return false;
    final res = await api.send('POST', '/categories/$categoryId/unlock', idempotent: true) as Map<String, dynamic>;
    final s = res['starter'] as Map<String, dynamic>?;
    state.applyCategoryOpened(
      categoryId,
      starter: s == null || !_knownSpecies(s['imageKey'])
          ? null
          : OwnedMonster(
              uid: '${s['userMonsterId']}',
              speciesId: s['imageKey'] as String,
              affection: Economy.starterAffection,
              inField: s['location'] == 'FIELD',
            ),
      tickets: res['availableTickets'] as int,
    );
    return true;
  }

  /// 습관 추가 (`POST /habits`, 중복 방지 키, 4-1 — 11-16에 서버로). 전엔 앱 안에서만 더해서 다시 켜면 사라졌다.
  /// 상한(5개) · 연 카테고리 검사는 서버가 한다 — 넘으면 422 `HABIT_LIMIT` · `CATEGORY_LOCKED` 문구가 토스트로.
  /// 오늘 체크인 대상에 들어가는지(체크인 전이면 오늘부터, 낸 뒤면 내일부터)는 서버가 정해서 체크인 대상을 다시 받는다.
  @override
  Future<Habit?> addHabit({
    required String name,
    required String categoryId,
    required int measureIndex,
    required double target,
    required int periodIndex,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || target <= 0) return null;
    final table = await _measureTable();
    final measureTypeId =
        table.entries.where((e) => e.value == (categoryId, measureIndex)).map((e) => e.key).firstOrNull;
    if (measureTypeId == null) return null;
    final res = await api.send('POST', '/habits', idempotent: true, body: {
      'categoryCode': categoryId,
      'measureTypeId': measureTypeId,
      'name': trimmed,
      'dailyTarget': target,
      'periodCode': _periodCodes[periodIndex.clamp(0, _periodCodes.length - 1)],
    }) as Map<String, dynamic>;
    final h = _habit(res, table);
    state.applyHabitAdded(h);
    _applyBoard(await api.get('/checkins/today') as Map<String, dynamic>);
    return h;
  }

  /// 습관 그만두기 (`POST /habits/{id}/stop`, 4-1 — 11-16에 서버로). 마지막 1개면 422 `LAST_HABIT` 문구가 토스트로.
  /// 이미 받은 보상은 그대로, 체크인 대상은 서버에서 다시 받는다.
  @override
  Future<bool> removeHabit(Habit h) async {
    await api.send('POST', '/habits/${h.id}/stop');
    state.applyHabitStopped(h);
    _applyBoard(await api.get('/checkins/today') as Map<String, dynamic>);
    return true;
  }
}
