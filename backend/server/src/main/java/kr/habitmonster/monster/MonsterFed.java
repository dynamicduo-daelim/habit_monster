package kr.habitmonster.monster;

import java.time.LocalDate;

/**
 * 이벤트: 쿠키(간식)를 줬다 (v1.16, D-106) — 하루 첫 쿠키로 <b>기록된</b> 것만. 409로 거절된 쿠키 · 물약은 보내지 않는다.
 * 같은 트랜잭션에서 동기로 전달된다 (D-85). 받는 곳: 깜짝 퀘스트 {@code SURPRISE_COOKIE}.
 */
public record MonsterFed(long userId, long userMonsterId, LocalDate businessDate) {
}
