package kr.habitmonster.shop;

import java.time.LocalDate;

/**
 * 이벤트: 상점에서 아이템을 샀다 (구매가 성공해 골드가 빠진 뒤). 같은 트랜잭션에서 동기로 전달된다 (D-85).
 * 받는 곳: 깜짝 퀘스트 {@code SURPRISE_BUY_POTION}({@code POTION_S}).
 */
public record ItemPurchased(long userId, String itemCode, int quantity, LocalDate businessDate) {
}
