package kr.habitmonster.monster;

import java.time.LocalDate;

/**
 * 이벤트: 대화 상대가 <b>실제로 바뀌었다</b> (이미 그 몬스터였으면 보내지 않는다). 같은 트랜잭션에서 동기로 전달된다 (D-85).
 * 받는 곳: 깜짝 퀘스트 {@code SURPRISE_PARTNER}. (응답 레코드 {@code MonsterService.PartnerChanged}와 이름이 겹치지 않게 PartnerSet)
 */
public record PartnerSet(long userId, long userMonsterId, LocalDate businessDate) {
}
