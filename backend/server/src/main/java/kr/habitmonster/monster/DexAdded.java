package kr.habitmonster.monster;

/**
 * 이벤트: 도감에 <b>새 종</b>이 들어갔다 (포획 · 스타터 — 이미 가진 종이면 보내지 않는다).
 * 같은 트랜잭션에서 동기로 전달된다 (D-85). 받는 곳: 업적 {@code DEX_COUNT} (D-102).
 */
public record DexAdded(long userId, int speciesId) {
}
