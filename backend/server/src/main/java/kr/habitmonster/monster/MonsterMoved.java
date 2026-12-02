package kr.habitmonster.monster;

import java.time.LocalDate;

/**
 * 이벤트: 몬스터를 가방 ↔ 필드로 옮겼다 — 실제로 자리가 바뀐 것만 (이미 그 자리면 보내지 않는다).
 * 같은 트랜잭션에서 동기로 전달된다 (D-85). 받는 곳: 깜짝 {@code SURPRISE_MOVE} · 조건 깜짝 {@code COND_EMPTY_SPOT}(도착지가 FIELD일 때).
 *
 * @param location 옮겨 간 곳 ({@code FIELD} · {@code BAG})
 */
public record MonsterMoved(long userId, long userMonsterId, LocalDate businessDate, String location) {
}
