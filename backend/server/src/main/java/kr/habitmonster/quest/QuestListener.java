package kr.habitmonster.quest;

import kr.habitmonster.checkin.CheckinSubmitted;
import kr.habitmonster.dex.CategoryUnlocked;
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
	private final ShopService shop;

	QuestListener(QuestService quests, MonsterService monsters, ShopService shop) {
		this.quests = quests;
		this.monsters = monsters;
		this.shop = shop;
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
				// 조건 깜짝 (D-107): "외로운 ○○"(그 몬스터를 쓰다듬기) · "한 가족 사진"(그 카테고리 서로 다른 3마리)
				quests.progressTargeted(e.userId(), e.businessDate(), ConditionalQuests.LONELY, e.userMonsterId(), null);
				quests.raiseFamily(e.userId(), e.businessDate());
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
		// 조건 깜짝 "파트너의 한마디": 대상 파트너에게 건 말만
		quests.progressTargeted(e.userId(), e.businessDate(), ConditionalQuests.PARTNER_WORD, e.userMonsterId(), null);
	}

	// ---------- 깜짝 퀘스트만 올리는 이벤트 (v1.16, D-105) ----------
	/** 쿠키 → 깜짝 "한 입만" + 조건 깜짝 "시무룩한 ○○"(그 몬스터에게), 물약 → 조건 깜짝 "한 걸음만 더"(그 몬스터에게). */
	@EventListener
	void on(MonsterFed e) {
		if (ShopService.COOKIE.equals(e.itemCode())) {
			quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_COOKIE);
			quests.progressTargeted(e.userId(), e.businessDate(), ConditionalQuests.GLOOMY, e.userMonsterId(), null);
		} else {
			quests.progressTargeted(e.userId(), e.businessDate(), ConditionalQuests.ONE_STEP, e.userMonsterId(), null);
		}
	}

	@EventListener
	void on(ExploreDone e) {
		quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_EXPLORE);
	}

	@EventListener
	void on(MonsterMoved e) {
		quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_MOVE);
		if ("FIELD".equals(e.location())) { // 조건 깜짝 "빈자리가 쓸쓸해요": 가방 → 필드만
			quests.progressSurprise(e.userId(), e.businessDate(), ConditionalQuests.EMPTY_SPOT);
		}
	}

	@EventListener
	void on(PartnerSet e) {
		quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_PARTNER);
		if (e.firstTime()) { // 조건 깜짝 "오늘의 파트너": 파트너가 된 적 없는 몬스터를 골랐을 때만
			quests.progressSurprise(e.userId(), e.businessDate(), ConditionalQuests.PARTNER_TODAY);
		}
	}

	/** 깜짝 "장바구니 구경"은 하급 물약만, 조건 깜짝 "지갑이 무거워요"는 물약이면 어느 것이든. */
	@EventListener
	void on(ItemPurchased e) {
		if (ShopService.POTION_S.equals(e.itemCode())) {
			quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_BUY_POTION);
		}
		if (shop.isPotion(e.itemCode())) {
			quests.progressSurprise(e.userId(), e.businessDate(), ConditionalQuests.HEAVY_WALLET);
		}
	}

	@EventListener
	void on(DexViewed e) {
		quests.progressSurprise(e.userId(), e.businessDate(), QuestService.SURPRISE_DEX_VIEW);
		// 조건 깜짝 "미지의 그림자": 대상 카테고리를 열었을 때만
		quests.progressTargeted(e.userId(), e.businessDate(), ConditionalQuests.UNKNOWN_SHADOW, null, e.categoryCode());
	}

	/** 해금권으로 새 카테고리를 열었다 → 조건 깜짝 "새 땅을 열어요". */
	@EventListener
	void on(CategoryUnlocked e) {
		quests.progressSurprise(e.userId(), e.businessDate(), ConditionalQuests.UNLOCK);
	}

	@EventListener
	void on(TimerStopped e) {
		if (e.minutes() < 1) { // 켜자마자 끈 것은 세지 않는다 (12-07)
			return;
		}
		quests.progressDaily(e.userId(), e.businessDate(), QuestService.DAILY_TIMER);
	}
}
