package kr.habitmonster.monster;

import java.time.LocalDate;

/**
 * 이벤트: 대화 상대(파트너)를 실제로 바꿨다. 같은 트랜잭션에서 동기로 전달된다 (D-85).
 * 받는 곳: 깜짝 {@code SURPRISE_PARTNER} · 조건 깜짝 {@code COND_PARTNER_TODAY}({@code firstTime}일 때).
 * (응답 레코드 {@code MonsterService.PartnerChanged}와 이름이 겹치지 않게 {@code PartnerSet}.)
 *
 * @param firstTime 이 몬스터가 파트너가 되는 게 처음인지 ({@code monster.partner_log}에 줄이 새로 생겼는지)
 */
public record PartnerSet(long userId, long userMonsterId, LocalDate businessDate, boolean firstTime) {
}
