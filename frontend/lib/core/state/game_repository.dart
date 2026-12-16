import 'package:flutter/widgets.dart';

import '../../data/models.dart';
import '../../data/results.dart';

/// 화면이 게임 상태를 **바꿀 때** 쓰는 유일한 길. 읽기는 지금처럼 [GameState]에서 한다.
///
/// 화면은 이 인터페이스만 알고, 뒤에서 누가 계산하는지는 모른다:
/// - [LocalGameRepository] — 서버 없이 앱 안에서 계산 (지금 · 시연용). 규칙은 [GameState]에 있다.
/// - `HttpGameRepository` — 서버 API를 부르고 응답을 [GameState]에 반영 (3단계부터 API마다 붙인다).
///
/// 전부 `Future`인 이유: 서버를 부르면 기다려야 하고, 실패할 수 있다 (실패는 `ApiException`).
/// 결과 객체(`DailyCheckinResult` 등)는 API 응답과 같은 모양이라 두 구현이 같은 값을 돌려준다.
/// 서버 경로는 API 명세 v5 기준 (`docs/진행현황-및-계획.md`).
abstract class GameRepository {
  /// 처음 · 날짜가 바뀌었을 때 오늘 데이터를 다시 불러온다 (서버: `GET /me/status` 등).
  Future<void> load();

  /// 오늘 출석 (홈에 들어올 때, 하루 1번). 이미 했으면 false. 서버: `POST /me/attendance`.
  Future<bool> attend();

  // ---------- 온보딩 (POST /onboarding) ----------
  Future<void> completeOnboarding({
    required List<String> picked,
    required List<Habit> habits,
    String? starterCategory,
  });

  // ---------- 상점 (POST /shop/purchases) ----------
  /// [count]개를 산다. 골드가 모자라면 false.
  Future<bool> buy(ShopItem item, {int count = 1});

  // ---------- 체크인 (POST · PUT /checkins/today) ----------
  /// 오늘 첫 제출. 이미 냈으면 null.
  Future<DailyCheckinResult?> confirmCheckin(Map<String, double> answers);

  /// 다시 체크 (기록만 바뀌고 보상은 그대로). 아직 안 냈으면 null.
  Future<DailyCheckinResult?> resubmitCheckin(Map<String, double> answers);

  // ---------- 탐색 · 포획 (POST /explores · GET /explores/pending · POST /explores/{id}/capture) ----------
  /// 탐색 1회. 남은 횟수가 없으면 null.
  Future<EncounterResult?> explore();

  /// 오늘 처리하지 않은 등장 ("그만"을 눌렀거나 앱이 꺼졌을 때). 없으면 null. 로컬 모드는 늘 null.
  Future<EncounterResult?> pendingEncounter();

  /// [encounter]에서 나타난 몬스터에게 성실볼 1개. 볼이 없으면 null.
  Future<CatchResult?> throwBall(EncounterResult encounter);

  // ---------- 몬스터 (POST /monsters/{id}/… · PATCH location · PUT /me/partner) ----------
  /// 쓰다듬기 (하루 1회). 오른 호감도.
  Future<int> pet(OwnedMonster m);

  /// 놀아주기 (하루 1회). 오른 호감도.
  Future<int> play(OwnedMonster m);

  /// 물약 먹이기. 오른 레벨 수, 못 먹이면 -1.
  Future<int> feed(OwnedMonster m, ShopItem potion);

  /// 홈 필드에서 끌어 옮기기 — 몬스터마다 하루 1번 호감도 +1 (결정 D-20). 오른 호감도.
  /// 서버: **명세 v5 · DB v1.7에 아직 없음** (affection 행동은 PET · PLAY뿐) → 명세 · DB 다음 판에서 정한다.
  Future<int> dragMonster(OwnedMonster m);

  /// 필드 ↔ 가방. 칸 제한에 걸리면 false.
  Future<bool> moveMonster(OwnedMonster m, {required bool toField});

  /// 챗봇 대화 상대 바꾸기.
  Future<void> setPartner(OwnedMonster m);

  /// "말 걸기" 대사 (서버: `GET /monsters/{id}/line`, 호감도 단계별). null이면 화면이 앱 대사(`Catalog`)를 쓴다.
  Future<String?> talk(OwnedMonster m);

  // ---------- 도감 · 카테고리 (POST /categories/{code}/unlock) ----------
  Future<bool> openCategory(String categoryId);

  // ---------- 습관 (POST /habits · /habits/{id}/stop) ----------
  Future<Habit?> addHabit({
    required String name,
    required String categoryId,
    required int measureIndex,
    required double target,
    required int periodIndex,
  });

  Future<bool> removeHabit(Habit h);

  // ---------- 통계 (/stats, 4-4) ----------
  /// 통계 화면 값. 탭을 열 때마다 부른다 (서버: `GET /stats`, 시연: 앱 값 + 샘플 7일).
  Future<StatsData> loadStats();

  // ---------- 퀘스트 · 선물함 (/quests, 명세 v9 10장 · 기획 2026-11-26-선물함) ----------
  /// 오늘 · 이번 주 퀘스트와 받지 않은 선물. 선물함을 열 때마다 부른다.
  Future<QuestBoard> loadQuests();

  /// 선물 받기 → 받은 골드 (서버: `POST /gifts/{id}/claim`, 이미 받았으면 `GIFT_ALREADY_CLAIMED`).
  Future<int> claimGift(Gift g);

  /// 모두 받기 → 받은 골드 합계 (서버: `POST /gifts/claim-all`, 없으면 0).
  Future<int> claimAllGifts();

  // ---------- 챗봇 대화 해석 (AI, 결정 D-57) ----------
  /// 사용자가 쓴 말을 AI로 해석한다 (서버: `POST /checkins/today/interpret`). 확정하지 않는다.
  /// [history]는 직전 대화 (BOT · USER, 최대 10개), [draft]는 지금까지 정한 답.
  /// 시연 모드(서버 없음)는 AI가 없어서 null — 챗봇이 앱 안에서 간단히 숫자만 읽는다.
  Future<InterpretResult?> interpret({
    required String message,
    required List<(String, String)> history,
    required Map<String, double> draft,
    String? askingHabitId,
    Set<String> askedAgainHabitIds = const {},
  });

  /// 오늘 체크인(또는 다시 체크) 뒤 챗봇이 할 한 줄 (서버: `POST /checkins/today/dialogue`, 결정 D-64).
  /// 보상과 상관없는 말이라 **실패해도 오류를 띄우지 않고 null** → 챗봇이 대본 대사를 쓴다. 시연 모드도 null.
  Future<String?> checkinDialogue();

  /// 체크인 뒤 자유 대화 (서버: `POST /chat/talk`, 기획 2026-11-15). [history]는 직전 대화 (BOT · USER, 최대 10개).
  /// 시연 모드(서버 없음)는 AI가 없어서 null — 챗봇이 대본 대답을 쓴다. 하루 한도를 넘으면 `limited`.
  Future<TalkResult?> chatTalk({required String message, required List<(String, String)> history});
}

/// 위젯 트리 어디서든 `GameRepositoryScope.of(context)`로 꺼내 쓴다.
class GameRepositoryScope extends InheritedWidget {
  const GameRepositoryScope({super.key, required this.repository, required super.child});

  final GameRepository repository;

  static GameRepository of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<GameRepositoryScope>();
    assert(scope != null, 'GameRepositoryScope가 위젯 트리에 없습니다.');
    return scope!.repository;
  }

  @override
  bool updateShouldNotify(GameRepositoryScope oldWidget) => repository != oldWidget.repository;
}
