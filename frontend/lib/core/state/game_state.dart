import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/results.dart';
import '../constants/economy.dart';
import 'surprise_seen.dart';

/// 그날 습관을 얼마나 했는지: 전부 목표 달성 / 일부만.
enum DayHabitResult { all, partial }

/// 앱 전체 게임 상태. 지금은 메모리에만 있고, 나중에 로컬 저장소/백엔드와 연결한다.
class GameState extends ChangeNotifier {
  GameState({
    required this.gold,
    required this.balls,
    required this.monsters,
    required this.habits,
    required this.pickedCategories,
    required this.categoryPoints,
    this.encountersLeft = 0,
    this.streakDays = 0,
    this.dayCount = 1,
    math.Random? random,
  }) : _rand = random ?? math.Random();

  final math.Random _rand;

  int gold;
  int balls;
  int encountersLeft;
  int streakDays;
  int dayCount;
  final List<OwnedMonster> monsters;
  final List<Habit> habits;
  final List<String> pickedCategories;
  final Map<String, int> categoryPoints;
  final Map<String, int> inventory = {'s': 3, 'm': 1, 'l': 0, 'cookie': 2};
  String? chatPartnerUid;

  /// 오늘 체크인의 최신 값 (습관 id → 값, O/X는 1/0). 확정 전엔 비어 있다 (임시값은 챗봇에만).
  /// 다시 제출하면 이 값만 바뀐다 (DB `habit_checkin.value`).
  final Map<String, double> todayRecords = {};

  /// 첫 확정 때의 점수 (습관 id → 점수). 보상 기준이라 다시 제출해도 그대로다 (DB `habit_checkin.rewarded_score`).
  final Map<String, int> rewardedScores = {};

  /// 오늘 점수 상위 [Economy.dailyHabitCap]개로 반영된 습관 id (첫 확정 때 정해지고 바뀌지 않는다).
  final Set<String> countedToday = {};

  /// 오늘 체크인을 확정했는지. 확정 뒤에도 기록은 고칠 수 있지만([resubmitCheckin]) 보상은 첫 확정 그대로 (DB v1.5).
  bool checkedInToday = false;

  /// 방금 새 습관 화면에서 등록한 습관 (습관 탭의 NEW 표시용, 화면에만 쓰고 저장하지 않는다 — 기획 2026-11-26).
  String? lastAddedHabitId;

  // ---------- 퀘스트 · 선물함 (시연 모드, 기획 2026-11-26-선물함) ----------
  /// 오늘 몬스터에게 말을 걸었는지 · 공부 타이머로 기록했는지 (시연 퀘스트용, 저장하지 않음).
  bool talkedToday = false;
  bool timerUsedToday = false;

  /// 이번 주 어제까지 성실도 80% 이상이었던 날 수 (시연 데이터 — 시연은 지난 기록이 없어서, 샘플은 1일).
  /// 오늘까지 80%를 넘기면 주간 "성실도 80% 이상인 날 2일"을 시연에서도 끝낼 수 있다 (PR #26 리뷰).
  int pastGoodDaysThisWeek = 0;

  /// 받은 퀘스트 보상 (퀘스트 코드 + 날짜/주 키). 받기 전까지 선물함에 남는다.
  final Set<String> claimedQuestRewards = {};

  void noteTalked() {
    if (talkedToday) return;
    talkedToday = true;
    notifyListeners();
  }

  void noteTimerUsed() {
    if (timerUsedToday) return;
    timerUsedToday = true;
    notifyListeners();
  }

  static String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';
  static DateTime _monday(DateTime now) => DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
  String _rewardKey(Quest q, DateTime now) => '${q.code}@${q.weekly ? _dayKey(_monday(now)) : _dayKey(now)}';

  static Quest _q(String code, String title, int progress, int target, int gold, {bool weekly = false, String? lock}) => Quest(
        code: code,
        title: title,
        progress: progress.clamp(0, target),
        target: target,
        rewardGold: gold,
        status: lock != null ? QuestStatus.locked : (progress >= target ? QuestStatus.done : QuestStatus.inProgress),
        lockReason: lock,
        weekly: weekly,
      );

  /// 시연 일일 퀘스트 4개 (명세 v9: 오늘의 기록 3G · 쓰다듬기 · 타이머 · 말 걸기 각 1G).
  List<Quest> demoDailyQuests() {
    final hasTimeHabit = activeHabits.any((h) => measureOf(h).unit == '분');
    return [
      _q('DAILY_CHECKIN', '오늘의 기록', checkedInToday ? 1 : 0, 1, 3),
      _q('DAILY_PET', '몬스터 쓰다듬기', monsters.any((m) => m.pettedToday) ? 1 : 0, 1, 1),
      _q('DAILY_TIMER', '타이머 한 번 쓰기', timerUsedToday ? 1 : 0, 1, 1, lock: hasTimeHabit ? null : 'NO_TIMER_HABIT'),
      _q('DAILY_TALK', '몬스터에게 말 걸기', talkedToday ? 1 : 0, 1, 1),
    ];
  }

  /// 시연 주간 퀘스트 3개 (각 5G). 출석은 이번 주 월요일 ~ 오늘, 성실도는 [pastGoodDaysThisWeek] + 오늘, 카테고리는 오늘만 센다.
  List<Quest> demoWeeklyQuests({DateTime? now}) {
    final t = now ?? DateTime.now();
    final monday = _monday(t);
    var attended = 0;
    for (var d = monday; !d.isAfter(t); d = d.add(const Duration(days: 1))) {
      if (attendedOn(d, today: t)) attended++;
    }
    final goodDay = pastGoodDaysThisWeek + (checkedInToday && todayScore >= (maxDailyScore * 0.8).ceil() ? 1 : 0);
    final cats = {
      for (final h in activeHabits)
        if ((todayRecords[h.id] ?? 0) > 0) h.categoryId,
    }.length;
    return [
      _q('WEEKLY_ATTEND', '주 4일 출석', attended, 4, 5, weekly: true),
      _q('WEEKLY_GOOD_DAYS', '성실도 80% 이상인 날 2일', goodDay, 2, 5, weekly: true),
      _q('WEEKLY_CATEGORIES', '카테고리 3곳 체크인', cats, 3, 5,
          weekly: true, lock: pickedCategories.length < 3 ? 'NOT_ENOUGH_CATEGORIES' : null),
    ];
  }

  /// 완료했지만 아직 받지 않은 시연 퀘스트의 선물 (id = 퀘스트코드@날짜/주).
  List<Gift> demoGifts({DateTime? now}) {
    final t = now ?? DateTime.now();
    return [
      for (final q in [...demoWeeklyQuests(now: t), ...demoDailyQuests()])
        if (q.done && !claimedQuestRewards.contains(_rewardKey(q, t)))
          Gift(id: _rewardKey(q, t), title: q.title, gold: q.rewardGold, weekly: q.weekly),
    ];
  }

  /// 서버 모드인지 (선물 점을 `GET /me/status`의 `hasGift`로 그린다). `HttpGameRepository`가 켠다.
  bool serverGifts = false;

  /// 서버의 `hasGift` (v10). 선물함을 열어 목록을 받으면 그 결과로도 고친다.
  bool serverHasGift = false;

  /// 홈 선물함 아이콘의 점(•) — 받지 않은 선물이 있으면. 개수는 보이지 않는다 (명세 v10 · D-89).
  bool get hasPendingGift => serverGifts ? serverHasGift : demoGifts().isNotEmpty;

  QuestBoard demoQuestBoard() =>
      QuestBoard(enabled: true, daily: demoDailyQuests(), weekly: demoWeeklyQuests(), gifts: demoGifts());

  /// 시연 선물 받기: 아직 안 받았으면 골드를 주고 받은 골드를, 아니면 0.
  int claimDemoGift(Gift g) {
    if (claimedQuestRewards.contains(g.id)) return 0;
    claimedQuestRewards.add(g.id);
    gold += g.gold;
    notifyListeners();
    return g.gold;
  }

  /// `POST /gifts/…/claim` 응답: 받은 뒤 잔액 · 볼 개수 (서버 값).
  void applyGiftClaim({required int gold, required int balls}) {
    this.gold = gold;
    this.balls = balls;
    notifyListeners();
  }

  /// `GET /gifts` 뒤: 받지 않은 선물이 남았는지.
  void applyHasGift(bool v) {
    if (serverHasGift == v) return;
    serverHasGift = v;
    notifyListeners();
  }

  /// 오늘의 깜짝 퀘스트 (`GET /quests`의 `surprise`, 없으면 null). 퀘스트를 조회할 때마다 고친다.
  Quest? surprise;

  /// 사용자가 이 깜짝 퀘스트를 이미 봤는지 (알림을 띄웠거나 퀘스트 탭에서 확인). 안 봤으면 `!` · 탭 빨간 점.
  bool surpriseSeen = true;

  /// 조회 결과를 옮긴다. 다른 퀘스트가 나타났으면(코드가 다르면) [seen](기기 기록)을 따른다.
  /// 끝낸 퀘스트나 기기에 본 기록이 있는 퀘스트는 "봄" — 빨간 점이 없다.
  void applySurprise(Quest? q, {bool seen = false}) {
    final changed = surprise?.code != q?.code;
    surprise = q;
    if (q == null || q.done || seen) {
      surpriseSeen = true;
    } else if (changed) {
      surpriseSeen = false;
    }
    notifyListeners();
  }

  void markSurpriseSeen() {
    if (surpriseSeen) return;
    surpriseSeen = true;
    final code = surprise?.code;
    if (code != null) unawaited(SurpriseSeen.markSeen(code)); // 어디서 봤든 기기에 남긴다 (앱을 다시 켜도 점이 안 뜨게)
    notifyListeners();
  }

  /// 오늘 출석했는지 = 오늘 앱(홈)에 들어왔는지. 습관 체크인과는 별개다 (2026-10-10, 결정 D-15).
  bool attendedToday = false;

  /// 오늘 체크인한 카테고리 = 오늘 탐색 풀 (DB Q-15 `explore_quota_category`).
  final Set<String> exploreCategoriesToday = {};

  /// 도감에 등록된 종 (`SEEN` + `OWNED`): 탐색에서 한 번이라도 만났거나 가진 종. 몬스터를 내보내도 줄지 않는다.
  /// 잡지 않고 만나기만 해도 들어간다 (2026-10-15, D-17 · API 명세 v5).
  final Set<String> discoveredSpecies = {};

  /// 한 번이라도 가진(잡았거나 스타터로 받은) 종 (DB 도감 기록의 "처음 잡은 시각"이 있는 종 = `OWNED`).
  /// 카테고리 칸 진행(`dexCount`)은 이 수만 센다 (API 명세 v5). [discoveredSpecies]에도 항상 들어 있다.
  final Set<String> caughtSpecies = {};

  /// 서버 데이터를 다 불러왔는지. 서버 모드는 [GameState.empty]로 시작해 `HttpGameRepository.load()`가 채운 뒤 true가 된다
  /// (그 전엔 홈 대신 로딩 화면 — 결정 D-40). 서버 없이 쓰는 샘플 상태는 처음부터 true.
  bool loaded = true;

  /// 서버 모드에서 오늘 체크인할 습관 id (서버 순서, `GET /checkins/today`). 로컬 모드는 null → [activeHabits]를 묻는다.
  /// 제출 후에는 제출에 들어간 습관 (다시 체크 대상 — 기간을 채워 끝난 습관도 들어 있다).
  List<String>? serverCheckinIds;

  /// 서버 모드에서 습관마다 고를 수 있는 값 (서버 `options`, 오름차순). 로컬 모드는 비어 있다.
  final Map<String, List<double>> checkinOptions = {};

  /// 서버가 계산한 오늘의 최신 점수 (제출 · 다시 체크 응답). 없으면 [scoreOf]가 앱 공식으로 계산한다.
  final Map<String, int> serverScores = {};

  /// 서버 모드의 시작 상태: 아무것도 없고 [loaded]가 false. 로그아웃하면 다시 이 상태로 (다른 계정의 데이터가 남지 않게).
  factory GameState.empty({math.Random? random}) {
    final s = GameState(
      random: random,
      gold: 0,
      balls: 0,
      monsters: [],
      habits: [],
      pickedCategories: [],
      categoryPoints: {},
      dayCount: 0,
    )..loaded = false;
    s.inventory.updateAll((id, count) => 0);
    return s;
  }

  /// 디자인 시안과 같은 샘플 데이터 (DAY 12).
  factory GameState.sample({
    math.Random? random,
    int gold = Economy.startingGold,
    int balls = Economy.startingBalls,
  }) {
    final s = GameState(
      random: random,
      gold: gold,
      balls: balls,
      streakDays: 11,
      dayCount: 12,
      pickedCategories: ['ex', 'st', 'fd'],
      categoryPoints: {'ex': 64, 'st': 38, 'fd': 21, 'md': 0, 'sl': 0, 'mn': 0},
      monsters: [
        OwnedMonster(uid: 'm1', speciesId: 'monkey', level: 7, exp: 60, affection: 40),
        OwnedMonster(uid: 'm2', speciesId: 'mouse', level: 4, exp: 90, affection: 80),
        OwnedMonster(uid: 'm3', speciesId: 'turtle', level: 2, exp: 30, affection: 20),
      ],
      habits: [
        Habit(id: 'h1', name: '아침 러닝', categoryId: 'ex', measureIndex: 0, target: 30, periodIndex: 1),
        Habit(id: 'h2', name: '전공 공부', categoryId: 'st', measureIndex: 0, target: 60, periodIndex: 2),
        Habit(id: 'h3', name: '물 2L 마시기', categoryId: 'fd', measureIndex: 0, target: 2, periodIndex: 0),
      ],
    );
    s.chatPartnerUid = 'm2';
    s.pastGoodDaysThisWeek = 1; // 시연: 이번 주에 80% 넘긴 날이 하루 있었다
    s.discoveredSpecies.addAll(s.monsters.map((m) => m.speciesId));
    s.caughtSpecies.addAll(s.monsters.map((m) => m.speciesId));
    return s;
  }

  List<OwnedMonster> get fieldMonsters => monsters.where((m) => m.inField).toList();

  CategoryLevel categoryLevel(String categoryId) =>
      CategoryLevel.fromPoints(categoryPoints[categoryId] ?? 0);

  /// 지금 가진 개수 (물약은 가방, 성실볼은 [balls]).
  int ownedCount(ShopItem item) => item.id == Catalog.seongsilBall.id ? balls : (inventory[item.id] ?? 0);

  /// [count]개를 한 번에 산다. 골드가 모자라면 아무것도 안 하고 false.
  bool buy(ShopItem item, {int count = 1}) {
    final total = item.price * count;
    if (count < 1 || gold < total) return false;
    gold -= total;
    if (item.id == Catalog.seongsilBall.id) {
      balls += count;
    } else {
      inventory[item.id] = (inventory[item.id] ?? 0) + count;
    }
    notifyListeners();
    return true;
  }

  // ---------- 카테고리 슬롯 ----------
  /// 도감에 등록된(본) 종 수 (`seenCount`, 가진 종 포함).
  int get discoveredCount => discoveredSpecies.length;

  /// 가진 적 있는 종 수 (`dexCount`). 카테고리 칸은 이 수로 연다.
  int get caughtCount => caughtSpecies.length;

  /// 서버 모드에서 안 쓴 카테고리 해금권 수 (`GET /dex`의 `availableTickets`). 시연 모드는 null.
  int? serverTickets;

  /// 열 수 있는 카테고리 칸 수: 기본 3, 가진 종 5 · 10 · 15마리마다 +1 (카테고리 수를 넘지 않음).
  /// 서버 모드는 서버가 준 해금권 기준 = 연 카테고리 + 안 쓴 해금권 (4-3).
  int get categorySlotCount => (serverTickets != null
          ? pickedCategories.length + serverTickets!
          : Economy.categorySlots(caughtCount))
      .clamp(0, Catalog.categories.length);

  bool get canOpenCategory => pickedCategories.length < categorySlotCount;

  /// 빈 칸에 새 길을 연다. 그 길의 초기 몬스터도 함께 온다 ([grantStarter]).
  bool openCategory(String id) {
    if (!canOpenCategory || pickedCategories.contains(id)) return false;
    pickedCategories.add(id);
    grantStarter(id);
    notifyListeners();
    return true;
  }

  /// [categoryId] 길의 초기 몬스터를 준다 — 연 카테고리마다 1마리 (DB v1.5 `monster.starter_grant`).
  /// 그 종을 이미 데리고 있으면 그 몬스터를, 아직 그림이 없는 길(명상 · 절약)이면 null을 돌려준다.
  OwnedMonster? grantStarter(String categoryId) {
    final speciesId = Catalog.starters[categoryId];
    if (speciesId == null) return null;
    final own = monsters.where((m) => m.speciesId == speciesId).firstOrNull;
    if (own != null) return own;
    final m = OwnedMonster(
      uid: 'st_$speciesId',
      speciesId: speciesId,
      affection: Economy.starterAffection,
      inField: fieldMonsters.length < Economy.fieldCapacity,
    );
    monsters.add(m);
    discoveredSpecies.add(speciesId);
    caughtSpecies.add(speciesId);
    return m;
  }

  /// 물약 · 간식을 먹인다. 올라간 레벨 수를 돌려준다 (실패 시 -1).
  /// 간식(쿠키)은 EXP 없이 몬스터마다 하루 첫 번째에만 호감도 +[ShopItem.affection] (D-79) — 최종형에게도 줄 수 있다.
  int feed(OwnedMonster m, ShopItem item) {
    final have = inventory[item.id] ?? 0;
    if (have <= 0) return -1;
    if (item.isSnack) {
      inventory[item.id] = have - 1;
      if (!m.fedToday && m.affection < Economy.maxAffection) {
        m.affection = math.min(Economy.maxAffection, m.affection + item.affection);
        m.fedToday = true;
      }
      notifyListeners();
      return 0;
    }
    if (m.level >= Economy.finalEvolutionLevel) return -1;
    inventory[item.id] = have - 1;
    final ups = m.addExp(item.exp);
    notifyListeners();
    return ups;
  }

  // ---------- 오늘의 성실도 ----------
  /// 하루 성실도 만점 (습관 3개 × 25 = 75).
  static const int maxDailyScore = Economy.dailyHabitCap * Economy.maxSincerityPerHabit;

  /// 챗봇이 묻는 습관 (활성 습관 전부, 상한 [Economy.maxActiveHabits]).
  List<Habit> get activeHabits => habits.take(Economy.maxActiveHabits).toList();

  /// 오늘 체크인할 습관: 서버 모드면 서버가 정한 대상 ([serverCheckinIds]), 아니면 [activeHabits].
  List<Habit> get checkinHabits {
    final ids = serverCheckinIds;
    if (ids == null) return activeHabits;
    return [
      for (final id in ids)
        if (habits.where((h) => h.id == id).firstOrNull case final h?) h,
    ];
  }

  /// 기록할 값: 서버 선택지가 있으면 [raw]에 가장 가까운 선택지 (같은 거리면 작은 쪽), 없으면 그대로 (결정 D-42).
  /// 직접 입력한 값을 서버가 그대로 받게 되면 이 함수만 `raw`를 돌려주게 바꾸면 된다.
  double recordableValue(Habit h, double raw) {
    final options = checkinOptions[h.id];
    if (options == null || options.isEmpty || raw <= 0) return raw;
    var best = options.first;
    for (final o in options) {
      if ((o - raw).abs() < (best - raw).abs()) best = o;
    }
    return best;
  }

  /// 오늘 성실도에 들어간 습관. 확정 전엔 아직 정해지지 않아 앞에서부터 [Economy.dailyHabitCap]개를 보여준다.
  List<Habit> get countedHabits => checkedInToday
      ? activeHabits.where((h) => countedToday.contains(h.id)).toList()
      : activeHabits.take(Economy.dailyHabitCap).toList();

  Measure measureOf(Habit h) => Catalog.category(h.categoryId).measures[h.measureIndex];

  /// 오늘 기록한 (최신) 값의 성실도. 기록이 없으면 null.
  int? scoreOf(Habit h) {
    final v = todayRecords[h.id];
    if (v == null) return null;
    final server = serverScores[h.id];
    if (server != null) return server;
    return sincerityScore(measure: measureOf(h), target: h.target, value: v);
  }

  /// 보상에 쓰인 점수 = 첫 확정 때의 점수. 그때 답하지 않은 습관은 null.
  int? rewardedScoreOf(Habit h) => rewardedScores[h.id];

  /// 오늘의 성실도 = 반영된 습관의 첫 확정 점수 합 (받은 골드와 같다).
  /// 확정 뒤 습관을 그만둬도 줄지 않게, 습관 목록이 아니라 확정 기록에서 더한다.
  int get todayScore => countedToday.fold(0, (a, id) => a + (rewardedScores[id] ?? 0));
  int get checkedCount => activeHabits.where((h) => todayRecords.containsKey(h.id)).length;

  /// 상단 바 · 출석부의 연속 출석 (오늘 앱에 들어왔으면 +1).
  int get currentStreak => streakDays + (attendedToday ? 1 : 0);

  /// 오늘 출석 처리 (홈에 들어올 때 부른다). 이미 했으면 false — 하루 1번만 센다.
  bool attend() {
    if (attendedToday) return false;
    attendedToday = true;
    notifyListeners();
    return true;
  }

  /// [day]에 출석(앱 접속)했는지. 아직 날짜별 기록이 없어서 지금 이어지는 연속 출석 구간만 안다.
  bool attendedOn(DateTime day, {DateTime? today}) {
    final t = today ?? DateTime.now();
    final ago = DateTime.utc(t.year, t.month, t.day).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
    if (ago < 0) return false;
    return ago == 0 ? attendedToday : ago <= streakDays;
  }

  /// 오늘 습관을 얼마나 했는지 (출석부 오늘 칸). 체크인 전이면 null.
  /// 전부 = 오늘 물은 습관을 모두 기록했고, 모두 목표를 채웠다(점수 ≥ [Economy.targetHitScore]).
  /// 지난 날은 앱에 날짜별 기록이 없어 알 수 없다 (서버 API 제안 — 기획 2026-11-12-UI-다듬기).
  DayHabitResult? get todayHabitResult {
    if (!checkedInToday) return null;
    final hs = checkinHabits;
    if (hs.isEmpty) return null;
    final done = hs.where((h) => (scoreOf(h) ?? 0) >= Economy.targetHitScore).length;
    return done == hs.length ? DayHabitResult.all : DayHabitResult.partial;
  }

  /// 오늘 목표를 다 채우지 못한 습관 수 (출석부 문구).
  int get todayHabitsLeft =>
      checkinHabits.where((h) => (scoreOf(h) ?? 0) < Economy.targetHitScore).length;

  /// 이 습관이 오늘 반영됐는지 (확정 후에만 의미 있음).
  bool isCounted(Habit h) => countedToday.contains(h.id);

  // ---------- 체크인 (서버: POST /checkins) ----------
  /// 오늘 체크인을 한 번에 확정한다 (하루 1번). 이미 확정했으면 null — 기록을 고치려면 [resubmitCheckin].
  /// [answers]: 습관 id → 값. 점수 상위 [Economy.dailyHabitCap]개만 골드 · 카테고리 EXP에 반영하고,
  /// 카테고리 레벨이 오르면 레벨당 보너스를 준다. 확정하면 오늘 탐색 횟수와 탐색 풀(체크인한 카테고리)이 생긴다.
  DailyCheckinResult? confirmCheckin(Map<String, double> answers) {
    if (checkedInToday || answers.isEmpty) return null;
    final order = activeHabits.where((h) => answers.containsKey(h.id)).toList();
    final scored = [
      for (final h in order) (h, answers[h.id]!, sincerityScore(measure: measureOf(h), target: h.target, value: answers[h.id]!)),
    ];
    // 점수 높은 순 (같으면 습관 순서)으로 상위 N개
    final ranked = [...scored]..sort((a, b) => b.$3.compareTo(a.$3));
    final counted = ranked.take(Economy.dailyHabitCap).map((e) => e.$1.id).toSet();

    final before = {for (final c in pickedCategories) c: categoryLevel(c).level};
    var gold = 0;
    for (final (h, _, score) in scored) {
      if (!counted.contains(h.id)) continue;
      categoryPoints[h.categoryId] = (categoryPoints[h.categoryId] ?? 0) + score;
      gold += score * Economy.goldPerSincerity;
    }
    final levelUps = <String, int>{};
    for (final c in before.keys) {
      final ups = categoryLevel(c).level - before[c]!;
      if (ups > 0) {
        levelUps[c] = categoryLevel(c).level;
        gold += ups * Economy.categoryLevelUpGold;
      }
    }
    this.gold += gold;

    todayRecords
      ..clear()
      ..addAll({for (final e in scored) e.$1.id: e.$2});
    rewardedScores
      ..clear()
      ..addAll({for (final e in scored) e.$1.id: e.$3});
    countedToday
      ..clear()
      ..addAll(counted);
    exploreCategoriesToday
      ..clear()
      ..addAll(order.map((h) => h.categoryId));
    checkedInToday = true;
    // 전부 "못 했어"(값 0)로 제출한 날도 탐색은 1번 (API 명세 v4)
    final allMissed = scored.every((e) => e.$2 == 0);
    encountersLeft = allMissed ? Economy.encountersAllMissedDay : Economy.encountersPerDay;
    notifyListeners();
    return DailyCheckinResult(
      scores: [for (final (h, v, sc) in scored) HabitScore(habit: h, value: v, score: sc, counted: counted.contains(h.id))],
      goldEarned: gold,
      levelUps: levelUps,
      exploreCount: encountersLeft,
    );
  }

  /// 확정한 오늘 체크인을 다시 제출한다 (DB v1.5 `checkin_submission`). 아직 확정 전이면 null.
  /// 기록(값 · 점수)만 최신으로 바뀌고, 골드 · 카테고리 EXP · 반영 습관 · 탐색 횟수는 첫 확정 그대로다.
  /// 돌려주는 결과의 `counted`는 첫 확정 때 반영됐는지, `goldEarned`는 항상 0.
  DailyCheckinResult? resubmitCheckin(Map<String, double> answers) {
    if (!checkedInToday || answers.isEmpty) return null;
    final order = activeHabits.where((h) => answers.containsKey(h.id)).toList();
    todayRecords.addAll({for (final h in order) h.id: answers[h.id]!});
    notifyListeners();
    return DailyCheckinResult(
      scores: [
        for (final h in order)
          HabitScore(habit: h, value: answers[h.id]!, score: scoreOf(h)!, counted: countedToday.contains(h.id)),
      ],
      goldEarned: 0,
      levelUps: const {},
      exploreCount: 0,
    );
  }

  // ---------- 탐색 (서버: POST /explore) ----------
  /// 지금 탐색에서 만날 수 있는 종: 오늘 체크인한 (열린) 카테고리이고, 카테고리 레벨이 출현 레벨 이상.
  List<MonsterSpecies> get encounterPool => Catalog.species
      .where((sp) =>
          exploreCategoriesToday.contains(sp.categoryId) &&
          pickedCategories.contains(sp.categoryId) &&
          sp.unlockLevel <= categoryLevel(sp.categoryId).level)
      .toList();

  /// 탐색 1회 (API 명세 v4 `POST /explores`). 남은 횟수가 없으면 null.
  /// [Economy.exploreMissRate] 확률로 꽝 (횟수는 쓴다). 나온 종은 잡지 않아도 도감에 등록된다.
  /// 가진 종이 나오면 볼 없이 바로 [Economy.duplicateMonsterGold]골드, 안 가진 종이면 볼을 던질 수 있다.
  EncounterResult? explore() {
    if (encountersLeft <= 0) return null;
    encountersLeft -= 1;
    final pool = encounterPool;
    notifyListeners();
    if (pool.isEmpty) return const EncounterResult(emptyPool: true);
    if (_rand.nextDouble() < Economy.exploreMissRate) return const EncounterResult();
    final sp = pool[_rand.nextInt(pool.length)];
    final owned = monsters.any((m) => m.speciesId == sp.id);
    final newlySeen = !owned && !discoveredSpecies.contains(sp.id);
    discoveredSpecies.add(sp.id); // 만나기만 해도 도감에 등록 (잡는 건 별개)
    if (owned) gold += Economy.duplicateMonsterGold;
    notifyListeners();
    return EncounterResult(
      species: sp,
      alreadyOwned: owned,
      gold: owned ? Economy.duplicateMonsterGold : 0,
      newlySeen: newlySeen,
    );
  }

  /// 성실볼을 던졌을 때 [sp]가 잡힐 확률 (희귀할수록 낮다).
  double captureRateOf(MonsterSpecies sp) => Economy.captureRate[sp.stars] ?? Economy.captureRate.values.last;

  /// 만난 (안 가진) 몬스터에게 성실볼 1개를 던진다. 볼이 없거나 이미 가진 종이면 null.
  /// [captureRateOf] 확률로 잡히고, 아니면 도망간다.
  CatchResult? throwBall(MonsterSpecies sp) {
    if (balls <= 0 || monsters.any((m) => m.speciesId == sp.id)) return null;
    balls -= 1;
    final CatchResult result;
    if (_rand.nextDouble() >= captureRateOf(sp)) {
      result = CatchResult(kind: CatchKind.escaped, species: sp);
    } else {
      final toField = fieldMonsters.length < Economy.fieldCapacity;
      final m = OwnedMonster(uid: 'n${monsters.length}_${sp.id}', speciesId: sp.id, inField: toField);
      monsters.add(m);
      discoveredSpecies.add(sp.id);
      caughtSpecies.add(sp.id);
      result = CatchResult(kind: CatchKind.newMonster, species: sp, monster: m, toField: toField);
    }
    notifyListeners();
    return result;
  }

  OwnedMonster? monsterByUid(String? uid) => monsters.where((m) => m.uid == uid).firstOrNull;

  // ---------- 교감 ----------
  /// 쓰다듬기 완료 (하루 1회). 실제로 오른 호감도를 돌려준다.
  int pet(OwnedMonster m) {
    final gain = math.min(Economy.petAffectionGain, Economy.maxAffection - m.affection);
    m.affection += gain;
    m.pettedToday = true;
    notifyListeners();
    return gain;
  }

  /// 놀아주기. 오늘 처음이고 호감도가 꽉 차지 않았으면 +1.
  int play(OwnedMonster m) {
    if (m.playedToday || m.affection >= Economy.maxAffection) return 0;
    m.affection += Economy.playAffectionGain;
    m.playedToday = true;
    notifyListeners();
    return Economy.playAffectionGain;
  }

  /// 홈 필드에서 끌어 옮기기. 오늘 처음이고 호감도가 꽉 차지 않았으면 +1 (몬스터마다 하루 1번).
  int drag(OwnedMonster m) {
    if (m.draggedToday || m.affection >= Economy.maxAffection) return 0;
    m.affection += Economy.dragAffectionGain;
    m.draggedToday = true;
    notifyListeners();
    return Economy.dragAffectionGain;
  }

  bool moveMonster(OwnedMonster m, {required bool toField}) {
    if (toField && fieldMonsters.length >= Economy.fieldCapacity) return false;
    if (!toField && fieldMonsters.length <= 1) return false;
    m.inField = toField;
    notifyListeners();
    return true;
  }

  // ---------- 습관 추가 · 그만두기 (서버: POST · DELETE /habits) ----------
  int _habitSeq = 0;

  /// 습관을 더 넣을 수 있는지 (최대 [Economy.maxActiveHabits]개).
  bool get canAddHabit => habits.length < Economy.maxActiveHabits;

  /// 습관을 그만둘 수 있는지 (마지막 1개는 남긴다 — 체크할 습관이 없으면 앱의 흐름이 끊긴다).
  bool get canRemoveHabit => habits.length > 1;

  /// 새 습관을 등록한다. 꽉 찼거나, 열지 않은 카테고리거나, 이름 · 목표가 비었으면 null.
  /// 오늘 이미 체크인을 확정했다면 이 습관은 내일부터 보상에 반영된다 (보상은 첫 확정 기준).
  /// 같은 이름의 습관이 이미 있는지 (앞뒤 빈칸 · 대소문자 · 띄어쓰기 무시). 중복 등록을 막는다 (11-26).
  bool hasHabitNamed(String name) {
    String norm(String v) => v.replaceAll(RegExp(r'\s+'), '').toLowerCase();
    final n = norm(name);
    return n.isNotEmpty && habits.any((h) => norm(h.name) == n);
  }

  Habit? addHabit({
    required String name,
    required String categoryId,
    required int measureIndex,
    required double target,
    required int periodIndex,
  }) {
    final trimmed = name.trim();
    if (!canAddHabit || trimmed.isEmpty || target <= 0 || !pickedCategories.contains(categoryId)) return null;
    if (hasHabitNamed(trimmed)) return null; // 같은 이름은 두 번 만들지 않는다 (11-26 피드백 "습관 겹침")
    final h = Habit(
      id: 'nh${_habitSeq++}',
      name: trimmed,
      categoryId: categoryId,
      measureIndex: measureIndex,
      target: target,
      periodIndex: periodIndex,
    );
    habits.add(h);
    notifyListeners();
    return h;
  }

  /// 습관을 그만둔다. 이미 받은 골드 · 카테고리 경험치 · 오늘의 성실도는 그대로 둔다. 마지막 1개면 false.
  bool removeHabit(Habit h) {
    if (!canRemoveHabit || !habits.remove(h)) return false;
    todayRecords.remove(h.id);
    notifyListeners();
    return true;
  }

  /// 온보딩 1~2단계 결과를 반영한다 (시안의 `enterApp`).
  /// 길을 안 골랐거나 습관이 없으면 기존(샘플) 값을 그대로 둔다.
  void completeOnboarding({
    required List<String> picked,
    required List<Habit> habits,
    String? starterCategory,
  }) {
    if (picked.isNotEmpty) {
      pickedCategories
        ..clear()
        ..addAll(picked);
    } else if (pickedCategories.isEmpty) {
      pickedCategories.addAll(Catalog.defaultCategories);
    }
    if (habits.isNotEmpty) {
      this.habits
        ..clear()
        ..addAll(habits);
    }

    // 처음에는 루틴몬 1마리만 — 고른 첫 파트너(안 골랐으면 첫 길)의 스타터 (11-26 피드백 "초반 루틴몬은 1마리").
    // 나머지 길의 몬스터는 탐색으로 만난다. 서버는 아직 길마다 1마리(명세 v10 `starters`) — 제안 docs/제안/2026-11-26-스타터-1마리.md
    monsters.clear();
    discoveredSpecies.clear();
    caughtSpecies.clear();
    final first = starterCategory ?? pickedCategories.first;
    chatPartnerUid = grantStarter(first)?.uid;
    notifyListeners();
  }

  void touch() => notifyListeners();

  // ---------- 서버 응답 반영 (HttpGameRepository만 부른다) ----------
  // 규칙(점수 · 보상 계산)은 서버가 하고, 여기선 받은 값을 그대로 옮긴다. 다 옮긴 뒤 [markLoaded]가 한 번에 다시 그린다.

  /// `GET /me/status`: 상단 바 값. 연속 출석은 [applyAttendance]가 오늘 출석까지 반영한다.
  void applyStatus({
    required int gold,
    required int balls,
    required int currentStreak,
    required bool checkedInToday,
    required int exploreRemaining,
    required int dayCount,
  }) {
    this.gold = gold;
    this.balls = balls;
    streakDays = currentStreak;
    attendedToday = false;
    this.checkedInToday = checkedInToday;
    encountersLeft = exploreRemaining;
    this.dayCount = dayCount;
  }

  /// `POST /me/attendance` 응답. 서버의 연속 일수는 오늘을 포함하므로 [currentStreak] = 어제까지 + 오늘 1.
  void applyAttendance({required int currentStreak}) {
    attendedToday = true;
    streakDays = math.max(0, currentStreak - 1);
    notifyListeners();
  }

  /// `GET /categories`의 연 카테고리 (카테고리 순서).
  void applyCategories(List<String> opened) {
    pickedCategories
      ..clear()
      ..addAll(opened);
  }

  /// `GET /monsters` + 마리마다 `GET /monsters/{id}`. 가진 종은 도감에도 (본 종 · 탐색 기록은 3-4단계).
  void applyMonsters(List<OwnedMonster> list, {String? partnerUid}) {
    monsters
      ..clear()
      ..addAll(list);
    chatPartnerUid = partnerUid ?? monsters.firstOrNull?.uid;
    caughtSpecies.addAll(list.map((m) => m.speciesId));
    discoveredSpecies.addAll(list.map((m) => m.speciesId));
  }

  /// `GET /habits` (진행 중 + 기간을 채운 습관).
  void applyHabits(List<Habit> list) {
    habits
      ..clear()
      ..addAll(list);
  }

  /// `POST /habits` 응답의 새 습관 (서버가 정한 id). 상한 · 카테고리 검사는 서버가 했다.
  void applyHabitAdded(Habit h) {
    habits.add(h);
    notifyListeners();
  }

  /// `POST /habits/{id}/stop` 성공. 이미 받은 골드 · 경험치 · 오늘의 성실도는 그대로 ([removeHabit]과 같음).
  void applyHabitStopped(Habit h) {
    habits.removeWhere((x) => x.id == h.id);
    todayRecords.remove(h.id);
    notifyListeners();
  }

  /// `GET /dex` · `GET /dex/categories/{code}`: 본 종(가진 종 포함) · 가진 종 · 안 쓴 해금권. 앱을 다시 켜도 본 종이 남는다 (4-3).
  void applyDex({required Set<String> seen, required Set<String> owned, required int tickets}) {
    discoveredSpecies.addAll(seen);
    caughtSpecies.addAll(owned);
    serverTickets = tickets;
  }

  /// `POST /categories/{code}/unlock` 응답: 연 카테고리 · 시작 몬스터 · 남은 해금권.
  void applyCategoryOpened(String categoryId, {OwnedMonster? starter, required int tickets}) {
    pickedCategories.add(categoryId);
    if (starter != null) {
      monsters.add(starter);
      discoveredSpecies.add(starter.speciesId);
      caughtSpecies.add(starter.speciesId);
    }
    serverTickets = tickets;
    notifyListeners();
  }

  /// `GET /inventory`의 물약 (앱 아이템 id → 개수). 없는 물약은 0.
  void applyPotions(Map<String, int> counts) {
    inventory.updateAll((id, _) => counts[id] ?? 0);
  }

  /// 오늘 그 습관을 했는지 (통계 "습관별 성적", 12-08): 기록 없으면 null, 점수가 났으면(OX는 "했어") true.
  bool? doneToday(Habit h) {
    final v = todayRecords[h.id];
    if (v == null) return null;
    return measureOf(h).isOX ? v > 0 : (rewardedScoreOf(h) ?? 0) > 0;
  }

  /// `GET /me/today`가 체크인 후일 때: 습관 id → 보상 기준 값 · 점수, 반영된 습관.
  /// 기록 값은 첫 제출 값이다 (다시 체크한 최신 값은 3-3단계의 `GET /checkins/today`에서).
  void applyToday({required Map<String, double> values, required Map<String, int> scores, required Set<String> counted}) {
    todayRecords
      ..clear()
      ..addAll(values);
    rewardedScores
      ..clear()
      ..addAll(scores);
    countedToday
      ..clear()
      ..addAll(counted);
  }

  /// `GET /checkins/today`: 오늘 체크인 대상 · 선택지. 제출 후면 [latest]에 다시 체크까지 반영한 최신 값.
  void applyCheckinBoard({
    required List<String> ids,
    required Map<String, List<double>> options,
    required Map<String, double> latest,
  }) {
    serverCheckinIds = ids;
    checkinOptions
      ..clear()
      ..addAll(options);
    serverScores.clear();
    todayRecords.addAll(latest);
  }

  /// `POST /checkins/today` 응답: 보상은 서버가 계산한 값 그대로. 탐색 후보는 연 카테고리 전부 (결정 B4).
  /// [categoryExp]: 카테고리 → 서버의 누적 경험치 (앱 [CategoryLevel.fromPoints]와 같은 공식이라 그대로 넣는다).
  void applyCheckinResult({
    required int gold,
    required Map<String, double> values,
    required Map<String, int> scores,
    required Set<String> counted,
    required int exploreTotal,
    required Map<String, int> categoryExp,
  }) {
    this.gold = gold;
    todayRecords
      ..clear()
      ..addAll(values);
    rewardedScores
      ..clear()
      ..addAll(scores);
    serverScores
      ..clear()
      ..addAll(scores);
    countedToday
      ..clear()
      ..addAll(counted);
    categoryPoints.addAll(categoryExp);
    exploreCategoriesToday
      ..clear()
      ..addAll(pickedCategories);
    encountersLeft = exploreTotal;
    checkedInToday = true;
    notifyListeners();
  }

  /// `POST /explores` 응답: 골드 · 남은 횟수, 안 가진 종이 나왔으면 도감에 "본 종"으로.
  /// 본 종은 지금 서버에서 다시 불러오지 않는다 (도감 API는 4단계) — 앱을 다시 켜면 가진 종만 남는다.
  void applyExplore({required int gold, required int exploreRemaining, String? seenSpeciesId}) {
    this.gold = gold;
    encountersLeft = exploreRemaining;
    if (seenSpeciesId != null) discoveredSpecies.add(seenSpeciesId);
    notifyListeners();
  }

  /// `POST /explores/{id}/capture` 응답: 남은 볼, 잡았으면 새 몬스터 (도감 = 가진 종).
  void applyCapture({required int balls, OwnedMonster? caught}) {
    this.balls = balls;
    if (caught != null) {
      monsters.add(caught);
      discoveredSpecies.add(caught.speciesId);
      caughtSpecies.add(caught.speciesId);
    }
    notifyListeners();
  }

  /// `POST /shop/purchases` 응답: 골드 · 산 뒤 가방 개수 (성실볼은 [balls]).
  void applyPurchase({required int gold, required ShopItem item, required int quantity}) {
    this.gold = gold;
    if (item.id == Catalog.seongsilBall.id) {
      balls = quantity;
    } else {
      inventory[item.id] = quantity;
    }
    notifyListeners();
  }

  /// `POST /monsters/{id}/feed` 응답: 경험치를 앱 공식으로 더한 뒤 레벨은 서버 값으로 맞춘다 (둘 다 레벨당 125).
  /// [affection]은 쿠키일 때 서버가 준 지금 호감도 (`affection`, 물약은 null).
  void applyFeed(OwnedMonster m,
      {required ShopItem potion, required int expGained, required int levelAfter, required int remaining, int? affection}) {
    m.addExp(expGained);
    m.level = levelAfter;
    inventory[potion.id] = remaining;
    if (affection != null) {
      m.affection = affection;
      m.fedToday = true;
    }
    notifyListeners();
  }

  /// 쿠키 409 `ALREADY_DONE_TODAY`: 호감도는 그대로, 오늘 먹은 것으로만 표시.
  void applyFeedRefused(OwnedMonster m) {
    m.fedToday = true;
    notifyListeners();
  }

  /// `POST /monsters/{id}/affection` 응답 (또는 409 "오늘 이미" — [affection] 없이 오늘 한 것만 표시).
  void applyAffection(OwnedMonster m, {required bool pet, int? affection}) {
    if (affection != null) m.affection = affection;
    if (pet) {
      m.pettedToday = true;
    } else {
      m.playedToday = true;
    }
    notifyListeners();
  }

  /// 필드 끌기(`DRAG`) 응답. 오늘 이미 받았으면 서버가 200 `gain: 0`.
  void applyDrag(OwnedMonster m, {required int affection}) {
    m.affection = affection;
    m.draggedToday = true;
    notifyListeners();
  }

  /// `PATCH /monsters/{id}/location` · `PUT /me/partner` 응답.
  void applyLocation(OwnedMonster m, {required bool inField}) {
    m.inField = inField;
    notifyListeners();
  }

  void applyPartner(String uid) {
    chatPartnerUid = uid;
    notifyListeners();
  }

  /// `PUT /checkins/today` 응답: 최신 값 · 점수만 (보상은 첫 제출 그대로).
  void applyRecheck({required Map<String, double> values, required Map<String, int> scores}) {
    todayRecords.addAll(values);
    serverScores.addAll(scores);
    notifyListeners();
  }

  void markLoaded() {
    loaded = true;
    notifyListeners();
  }
}

/// 위젯 트리 어디서든 `GameScope.of(context)`로 상태를 꺼내 쓰고, 바뀌면 다시 그린다.
class GameScope extends InheritedNotifier<GameState> {
  const GameScope({super.key, required GameState super.notifier, required super.child});

  static GameState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<GameScope>();
    assert(scope != null, 'GameScope가 위젯 트리에 없습니다.');
    return scope!.notifier!;
  }

  /// 다시 그리기 구독 없이 읽기만 할 때 (타이머 · 버튼 콜백 안에서).
  static GameState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<GameScope>();
    assert(scope != null, 'GameScope가 위젯 트리에 없습니다.');
    return scope!.notifier!;
  }
}
