package kr.habitmonster.dex;

import java.time.LocalDate;

/**
 * 이벤트: 해금권으로 새 카테고리를 열었다 (v1.17, D-107). 같은 트랜잭션에서 동기로 전달된다 (D-85).
 * 받는 곳: 조건 깜짝 {@code COND_UNLOCK}. (온보딩으로 처음 연 카테고리는 아니다.)
 */
public record CategoryUnlocked(long userId, LocalDate businessDate, String categoryCode) {
}
