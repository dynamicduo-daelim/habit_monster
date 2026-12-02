package kr.habitmonster.monster;

import java.time.LocalDate;

/**
 * 이벤트: 몬스터에게 간식을 줬다 — 쿠키(v1.16, D-106)는 하루 첫 쿠키로 <b>기록된</b> 것만, 물약(v1.17, D-107)은 먹은 것만.
 * 409 · 422로 거절된 요청은 보내지 않는다. 같은 트랜잭션에서 동기로 전달된다 (D-85).
 * 받는 곳: 깜짝 {@code SURPRISE_COOKIE}(쿠키) · 조건 깜짝 {@code COND_GLOOMY}(쿠키) · {@code COND_ONE_STEP}(물약).
 *
 * @param itemCode {@code COOKIE} 또는 물약 코드
 */
public record MonsterFed(long userId, long userMonsterId, LocalDate businessDate, String itemCode) {
}
