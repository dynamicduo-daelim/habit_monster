import '../../data/models.dart';
import '../../data/results.dart';
import '../constants/economy.dart';
import 'game_repository.dart';
import 'game_state.dart';

/// 서버 없이 앱 안에서 계산하는 [GameRepository]. 규칙은 전부 [GameState]의 메서드에 있다 (그 테스트도 그대로).
/// `API_BASE_URL` 없이 빌드했을 때(시연 · 화면 개발)와 테스트에서 쓴다.
class LocalGameRepository implements GameRepository {
  LocalGameRepository(this.state);

  final GameState state;

  @override
  Future<void> load() async {}

  @override
  Future<bool> attend() async => state.attend();

  @override
  Future<void> completeOnboarding({
    required List<String> picked,
    required List<Habit> habits,
    String? starterCategory,
  }) async =>
      state.completeOnboarding(picked: picked, habits: habits, starterCategory: starterCategory);

  @override
  Future<bool> buy(ShopItem item, {int count = 1}) async => state.buy(item, count: count);

  @override
  Future<DailyCheckinResult?> confirmCheckin(Map<String, double> answers) async => state.confirmCheckin(answers);

  @override
  Future<DailyCheckinResult?> resubmitCheckin(Map<String, double> answers) async => state.resubmitCheckin(answers);

  @override
  Future<EncounterResult?> explore() async => state.explore();

  @override
  Future<EncounterResult?> pendingEncounter() async => null;

  @override
  Future<CatchResult?> throwBall(EncounterResult encounter) async => state.throwBall(encounter.species!);

  @override
  Future<int> pet(OwnedMonster m) async => state.pet(m);

  @override
  Future<int> play(OwnedMonster m) async => state.play(m);

  @override
  Future<int> feed(OwnedMonster m, ShopItem potion) async => state.feed(m, potion);

  @override
  Future<int> dragMonster(OwnedMonster m) async => state.drag(m);

  @override
  Future<bool> moveMonster(OwnedMonster m, {required bool toField}) async => state.moveMonster(m, toField: toField);

  @override
  Future<void> setPartner(OwnedMonster m) async {
    state.chatPartnerUid = m.uid;
    state.touch();
  }

  @override
  Future<String?> talk(OwnedMonster m) async {
    state.noteTalked(); // 시연 퀘스트 "몬스터에게 말 걸기"
    return null;
  }

  @override
  Future<bool> openCategory(String categoryId) async => state.openCategory(categoryId);

  @override
  Future<Habit?> addHabit({
    required String name,
    required String categoryId,
    required int measureIndex,
    required double target,
    required int periodIndex,
  }) async =>
      state.addHabit(
        name: name,
        categoryId: categoryId,
        measureIndex: measureIndex,
        target: target,
        periodIndex: periodIndex,
      );

  @override
  Future<bool> removeHabit(Habit h) async => state.removeHabit(h);

  /// 시연 모드 통계: 연속 출석 · 카테고리 레벨은 앱 값, 지난 6일 성실도는 시안의 샘플 값 (기록이 없어서).
  /// 시연 모드에는 AI가 없다 (키는 서버에만 — D-57).
  @override
  Future<InterpretResult?> interpret({
    required String message,
    required List<(String, String)> history,
    required Map<String, double> draft,
    String? askingHabitId,
    Set<String> askedAgainHabitIds = const {},
  }) async =>
      null;

  /// 시연 모드에는 서버 대사가 없다 → 챗봇이 대본 대사를 쓴다.
  @override
  Future<String?> checkinDialogue() async => null;

  /// 시연 모드에는 AI가 없다 → 챗봇이 대본 대답을 쓴다.
  @override
  Future<TalkResult?> chatTalk({required String message, required List<(String, String)> history}) async => null;

  @override
  Future<StatsData> loadStats() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayRate = state.countedToday.isEmpty
        ? null
        : (state.countedToday
                    .map((id) => ((state.rewardedScores[id] ?? 0) / Economy.targetHitScore).clamp(0, 1) * 100)
                    .reduce((a, b) => a + b) /
                state.countedToday.length)
            .round();
    final rates = <int?>[..._sampleRates, todayRate];
    final week = [
      for (var i = 0; i < 7; i++) (weekdayLabel(today.subtract(Duration(days: 6 - i))), rates[i]),
    ];
    final done = rates.whereType<int>().toList();
    return StatsData(
      currentStreak: state.currentStreak,
      longestStreak: state.currentStreak,
      last14Days: [for (var i = 13; i >= 0; i--) state.attendedOn(today.subtract(Duration(days: i)), today: today)],
      last7Days: week,
      averageRate: done.isEmpty ? null : (done.reduce((a, b) => a + b) / done.length).round(),
      categories: {for (final c in state.pickedCategories) c: state.categoryLevel(c)},
      habits: [
        for (final (i, h) in state.habits.indexed)
          HabitWeek(
            habitId: h.id,
            name: h.name,
            categoryId: h.categoryId,
            days: [..._sampleHabitDays[i % _sampleHabitDays.length], state.doneToday(h)],
          ),
      ],
    );
  }

  /// 시연용 지난 6일 습관 기록 (습관 순서대로 돌려 쓴다).
  static const List<List<bool?>> _sampleHabitDays = [
    [true, true, false, true, true, true],
    [true, false, true, false, false, true],
    [true, true, true, true, true, true],
    [false, true, null, true, true, false],
    [null, null, true, true, false, true],
  ];

  /// 시안의 지난 6일 점수(42 · 55 · 30 · 61 · 48 · 52 / 75)를 달성률 %로.
  static const _sampleRates = [56, 73, 40, 81, 64, 69];

  /// 시연 모드 퀘스트: 앱 값으로 계산하고, 완료한 보상은 받기 전까지 선물함에 남는다.
  @override
  Future<QuestBoard> loadQuests() async => state.demoQuestBoard();

  @override
  Future<int> claimGift(Gift g) async => state.claimDemoGift(g);

  @override
  Future<int> claimAllGifts() async {
    var total = 0;
    for (final g in state.demoGifts()) {
      total += state.claimDemoGift(g);
    }
    return total;
  }
}
