package kr.habitmonster.explore;

import java.time.LocalDate;

/**
 * 이벤트: 탐색({@code POST /explores})이 성공했다 — 결과(꽝 · 가진 종 · 등장)와 무관. 같은 트랜잭션에서 동기로 전달된다 (D-85).
 * 받는 곳: 깜짝 퀘스트 {@code SURPRISE_EXPLORE}. ({@code MonsterService.Explored} 응답 레코드와 겹치지 않게 ExploreDone)
 */
public record ExploreDone(long userId, LocalDate businessDate) {
}
