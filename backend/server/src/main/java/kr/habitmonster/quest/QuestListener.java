package kr.habitmonster.quest;

import kr.habitmonster.checkin.CheckinSubmitted;
import kr.habitmonster.dex.DexViewed;
import kr.habitmonster.explore.ExploreDone;
import kr.habitmonster.habit.Attended;
import kr.habitmonster.habit.TimerStopped;
import kr.habitmonster.monster.AffectionGiven;
import kr.habitmonster.monster.MonsterFed;
import kr.habitmonster.monster.MonsterMoved;
import kr.habitmonster.monster.MonsterService;
import kr.habitmonster.monster.MonsterTalked;
import kr.habitmonster.monster.PartnerSet;
import kr.habitmonster.shop.ItemPurchased;
import kr.habitmonster.shop.ShopService;

import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;

/**
 * 다른 모듈의 이벤트 → 퀘스트 진행 (결정 D-85). {@code @EventListener}는 보낸 쪽과 같은 스레드 · 같은 트랜잭션에서 바로 돈다
 * → 원래 행동과 퀘스트 진행이 함께 커밋되거나 함께 취소된다. 보내는 모듈은 퀘스트를 모른다.
 * 이벤트 목록은 {@code docs/quest/README.md}.
 */
@Component
class QuestListener {

	private final QuestService quests;
	private final MonsterService monsters;

	QuestListener(QuestService quests, MonsterService monsters) {
		this.quests = quests;
		this.monsters = monsters;
	}

	/** 일일 "오늘의 기록" + 주간(성실도 좋은 날 · 카테고리)을 다시 계산. */
	@EventListener
	void on(CheckinSubmitted e) {
		quests.progressDaily(e.userId(), e.businessDate(), QuestService.DAILY_CHECKIN);
		quests.refreshWeekly(e.userId(), e.businessDate());
	}

	/** 주간 "주 4일 출석"을 다시 계산. */
	@EventListener
	void on(Attended e) {
		quests.refreshWeekly(e.userId(), e.businessDate());
	}

	/** 쓰다듬기 → 일일 + 깜짝 "둘이서"(서로 다른 2마리), 놀아주기 → 깜짝 "놀이 시간", 끌기 → 깜짝 "번쩍"(서로 다른 2마리). */
	@EventListener
	void on(AffectionGiven e) {
		switch (e.action()) {
			case "PET" -> {
				quests.progressDaily(e.userId(), e.businessDate(), QuestService.DAILY_PET);
				quests.raiseSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_PET_TWO,
						() -> monsters.actionMonsterCount(e.userId(), e.businessDate(), "PET"));
			}
			case "PLAY" -> quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_PLAY);
			case "DRAG" -> quests.raiseSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_DRAG_TWO,
					() -> monsters.actionMonsterCount(e.userId(), e.businessDate(), "DRAG"));
			default -> {
			}
		}
	}

	/** 말 걸기 → 일일 + 깜짝 "수다 떨기"(서로 다른 3마리 — 센 몬스터를 따로 적는다). */
	@EventListener
	void on(MonsterTalked e) {
		quests.progressDaily(e.userId(), e.businessDate(), QuestService.DAILY_TALK);
		quests.talkedTo(e.userId(), e.userMonsterId(), e.businessDate());
	}

	// ---------- 깜짝 퀘스트만 올리는 이벤트 (v1.16, D-105) ----------
	@EventListener
	void on(MonsterFed e) {
		quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_COOKIE);
	}

	@EventListener
	void on(ExploreDone e) {
		quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_EXPLORE);
	}

	@EventListener
	void on(MonsterMoved e) {
		quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_MOVE);
	}

	@EventListener
	void on(PartnerSet e) {
		quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_PARTNER);
	}

	/** 하급 물약을 산 것만 센다. */
	@EventListener
	void on(ItemPurchased e) {
		if (ShopService.POTION_S.equals(e.itemCode())) {
			quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_BUY_POTION);
		}
	}

	@EventListener
	void on(DexViewed e) {
		quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_DEX_VIEW);
	}

	@EventListener
	void on(TimerStopped e) {
		quests.progressDaily(e.userId(), e.businessDate(), QuestService.DAILY_TIMER);
	}
}
