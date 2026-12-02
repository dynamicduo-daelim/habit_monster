package kr.habitmonster.dex;

import java.time.LocalDate;

/**
 * 이벤트: 도감 카테고리 상세({@code GET /dex/categories/{code}})를 열었다. GET이지만 기록이 남는 예외다 (말 걸기와 같음, D-87).
 * 같은 트랜잭션에서 동기로 전달된다 (D-85). 받는 곳: 깜짝 퀘스트 {@code SURPRISE_DEX_VIEW}.
 */
public record DexViewed(long userId, LocalDate businessDate) {
}
