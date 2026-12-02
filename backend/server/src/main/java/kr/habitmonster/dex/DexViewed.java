package kr.habitmonster.dex;

import java.time.LocalDate;

/**
 * 이벤트: 도감 카테고리 상세를 열었다 ({@code GET /dex/categories/{code}}, 요약 {@code GET /dex}는 아님).
 * 같은 트랜잭션에서 동기로 전달된다 (D-85). 받는 곳: 깜짝 {@code SURPRISE_DEX_VIEW} · 조건 깜짝 {@code COND_UNKNOWN_SHADOW}(그 카테고리일 때).
 *
 * @param categoryCode 연 카테고리
 */
public record DexViewed(long userId, LocalDate businessDate, String categoryCode) {
}
