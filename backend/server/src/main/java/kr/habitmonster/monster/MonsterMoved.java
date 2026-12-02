package kr.habitmonster.monster;

import java.time.LocalDate;

/**
 * 이벤트: 몬스터가 가방 ↔ 필드로 <b>실제로 옮겨졌다</b> (이미 그 자리라 그대로 돌려준 요청은 보내지 않는다). 같은 트랜잭션에서
 * 동기로 전달된다 (D-85). 받는 곳: 깜짝 퀘스트 {@code SURPRISE_MOVE}.
 */
public record MonsterMoved(long userId, long userMonsterId, LocalDate businessDate) {
}
