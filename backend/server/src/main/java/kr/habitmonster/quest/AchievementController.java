package kr.habitmonster.quest;

import kr.habitmonster.quest.AchievementService.Achievements;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/** 업적 API (API 명세 v12 12장). 조회 때 10종을 모두 판정한다 (그래서 받을 단계가 있으면 이 요청에서 기록 · 선물이 생긴다). */
@RestController
class AchievementController {

	private final AchievementService achievements;

	AchievementController(AchievementService achievements) {
		this.achievements = achievements;
	}

	@GetMapping("/achievements")
	Achievements achievements(@AuthenticationPrincipal Jwt jwt) {
		return achievements.list(Long.parseLong(jwt.getSubject()));
	}
}
