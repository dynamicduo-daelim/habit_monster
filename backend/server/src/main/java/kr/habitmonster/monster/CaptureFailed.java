package kr.habitmonster.monster;

/**
 * 이벤트: 볼을 던졌지만 놓쳤다 ({@code outcome = ESCAPED}). 같은 트랜잭션에서 동기로 전달된다 (D-85).
 * 받는 곳: 업적 {@code CAPTURE_ESCAPED} "아쉬운 이별" (D-108).
 */
public record CaptureFailed(long userId) {
}
