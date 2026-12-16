import 'models.dart';

/// 습관 하나의 오늘 기록 (DB `habit.habit_checkin`).
class HabitScore {
  const HabitScore({required this.habit, required this.value, required this.score, required this.counted});
  final Habit habit;

  /// 기록한 값 ("못 했어" = 0, O/X는 1 · 0).
  final double value;
  final int score;

  /// 점수 상위 [Economy.dailyHabitCap]개에 들어 골드 · 카테고리 EXP에 반영됐는지.
  final bool counted;
}

/// 하루 1번 일괄 확정한 체크인 결과. 백엔드 `POST /checkins` 응답과 같은 모양 (DB `habit.daily_checkin`).
/// 지금은 [GameState.confirmCheckin]이 로컬에서 계산하고, 서버를 붙이면 응답을 이 객체로 바꾸면 된다.
class DailyCheckinResult {
  const DailyCheckinResult({
    required this.scores,
    required this.goldEarned,
    required this.levelUps,
    required this.exploreCount,
    this.periodBonusGold = 0,
  });

  final List<HabitScore> scores;

  /// 받은 골드 (반영 점수 + 카테고리 레벨업 보너스).
  final int goldEarned;

  /// 레벨이 오른 카테고리 → 오른 뒤 레벨.
  final Map<String, int> levelUps;

  /// 오늘 받은 탐색 횟수.
  final int exploreCount;

  /// [goldEarned] 중 습관 기간을 채워 받은 보너스 (서버 `goldBreakdown.periodBonus`). 로컬 모드는 0.
  final int periodBonusGold;

  int get totalScore => scores.fold(0, (a, s) => a + s.score);
  int get countedScore => scores.where((s) => s.counted).fold(0, (a, s) => a + s.score);
}

/// 탐색 1회 결과. 백엔드 `POST /explores` 응답과 같은 모양 (API 명세 v5):
/// 꽝(`MISS`, species 없음) · 가진 종(`DUPLICATE`, 볼 없이 바로 골드) · 안 가진 종(`ENCOUNTER`, 볼을 던질 수 있음).
/// 안 가진 종은 아직 잡은 게 아니다. 잡기는 [GameState.throwBall] → [CatchResult].
class EncounterResult {
  const EncounterResult({
    this.species,
    this.alreadyOwned = false,
    this.emptyPool = false,
    this.gold = 0,
    this.exploreId,
    this.newlySeen = false,
    this.captureRate,
  });

  /// 만난 몬스터 종 (아무도 없었으면 null).
  final MonsterSpecies? species;

  /// 이미 가진 종인지 (`DUPLICATE`: 볼을 던지지 않고 [gold]를 바로 받는다).
  final bool alreadyOwned;

  /// 가진 종이 나와서 바로 받은 골드 (`goldAwarded`).
  final int gold;

  /// 아무도 없었던 이유가 "오늘 체크인한 길에 만날 몬스터가 아예 없어서"인지 (아니면 이번에만 안 나온 것).
  final bool emptyPool;

  /// 서버의 탐색 번호 (`exploreId`) — 볼을 던질 때 이 번호로 부른다. 로컬 모드는 null.
  final String? exploreId;

  /// 처음 만난 종이라 이번에 도감에 새로 등록됐는지 (`newlySeen`, "도감 등록!" 연출).
  final bool newlySeen;

  /// 서버가 알려 준 포획률 (`captureRate`, 0 ~ 1). 로컬 모드는 null → [GameState.captureRateOf].
  final double? captureRate;

  bool get found => species != null;

  /// 볼을 던질 수 있는 등장인지 (안 가진 종).
  bool get catchable => found && !alreadyOwned;
}

/// 성실볼 던지기 결과: 잡음(`CAPTURED`) · 놓침(`ESCAPED`, 도망가고 그 등장은 끝).
enum CatchKind { newMonster, escaped }

/// 성실볼 1개를 던진 결과. 백엔드 `POST /explores/{id}/capture` 응답과 같은 모양.
class CatchResult {
  const CatchResult({required this.kind, required this.species, this.monster, this.toField = false});

  final CatchKind kind;
  final MonsterSpecies species;

  /// 새로 얻은 몬스터 ([CatchKind.newMonster]일 때).
  final OwnedMonster? monster;

  /// 새 몬스터가 필드로 나왔는지 (꽉 찼으면 가방).
  final bool toField;

  bool get caught => kind == CatchKind.newMonster;
}

/// 통계 화면 한 번 그릴 값 (`GET /stats`, 4-4). 서버 모드는 서버 값, 시연 모드는 앱 값 + 샘플 7일.
class StatsData {
  const StatsData({
    required this.currentStreak,
    required this.longestStreak,
    required this.last14Days,
    required this.last7Days,
    required this.averageRate,
    required this.categories,
    this.habits = const [],
  });

  final int currentStreak;
  final int longestStreak;

  /// 최근 14일 출석 여부 — 오래된 날부터, 마지막이 오늘.
  final List<bool> last14Days;

  /// 최근 7일 (요일 한 글자, 달성률 %) — 오래된 날부터, 마지막이 오늘. 체크인 안 한 날은 null.
  final List<(String, int?)> last7Days;

  /// 체크인한 날만의 평균. 하루도 없으면 null.
  final int? averageRate;

  /// 연 카테고리 → 레벨 진행. 없는 카테고리는 "미등록".
  final Map<String, CategoryLevel> categories;

  /// 습관별 최근 7일 (12-08 "습관별 성적"). 서버가 아직 주지 않으면 빈 목록 → 화면에서 그 칸을 숨긴다.
  final List<HabitWeek> habits;
}

/// 습관 하나의 최근 7일: 했음(true) · 못 함(false) · 기록 없음(null). 오래된 날부터, 마지막이 오늘.
class HabitWeek {
  const HabitWeek({required this.habitId, required this.name, required this.categoryId, required this.days});
  final String habitId;
  final String name;
  final String categoryId;
  final List<bool?> days;

  int get doneCount => days.where((d) => d == true).length;
  int get recordedCount => days.where((d) => d != null).length;
}

/// 요일 한 글자 (월 ~ 일).
String weekdayLabel(DateTime day) => const ['월', '화', '수', '목', '금', '토', '일'][day.weekday - 1];

/// 챗봇 대화 해석 결과 (서버 `POST /checkins/today/interpret`, 결정 D-57). **아무것도 확정하지 않는다** —
/// 앱이 확인 카드로 보여 주고 사용자가 [맞아]를 누르면 체크인 제출로 간다.
class InterpretResult {
  const InterpretResult({
    required this.reply,
    required this.answers,
    this.askAgainHabitId,
    this.askAgainQuestion,
    this.safety = false,
    this.fromAi = true,
  });

  /// 몬스터의 대답 (점수 · 골드 숫자는 없다).
  final String reply;

  /// 해석한 기록 후보 (습관 id → 값). "못 했어"는 0. 서버가 선택지에 맞춘 값이다.
  final Map<String, double> answers;

  /// 다시 물어볼 습관과 질문 (값이 애매할 때).
  final String? askAgainHabitId;
  final String? askAgainQuestion;

  /// 힘든 감정 · 위기 신호를 감지했다 (게임 연출을 멈춘다).
  final bool safety;

  /// false = AI가 실패해 대본형 질문으로 돌아왔다.
  final bool fromAi;
}

/// 체크인 뒤 자유 대화의 대답 (서버 `POST /chat/talk`, 기획 2026-11-15-몬스터-대화 B). 아무것도 저장 · 확정하지 않는다.
class TalkResult {
  const TalkResult({required this.reply, this.safety = false, this.fromAi = true, this.limited = false});

  /// 대화 상대 몬스터의 대답 (자기 성격 · 말투로).
  final String reply;

  /// 힘든 감정 · 위기 신호 → 걱정하는 문구.
  final bool safety;

  /// false = AI가 실패해 대본형 대답.
  final bool fromAi;

  /// 오늘 AI 호출 한도(해석과 함께 60번)를 다 써서 대답하지 못했다 (서버 429).
  final bool limited;
}
