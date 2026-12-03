package kr.habitmonster.habit;

/**
 * 이벤트: 습관을 새로 만들었거나(진행 중 칸이 늘어남) 기간을 연장했다. 같은 트랜잭션에서 동기로 전달된다 (D-85).
 * 받는 곳: 업적 {@code HABITS_FIVE} · {@code FIRST_EXTEND} (D-108).
 */
public record HabitChanged(long userId) {
}
