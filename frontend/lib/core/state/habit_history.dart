import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 습관별 날짜 기록을 기기에 남기는 곳 (12-08, 통계 "습관별 성적").
/// 서버 `GET /stats`에 습관별 7일이 생기기 전까지(제안 `docs/제안/2026-12-08-통계-습관별-7일.md`) 서버 모드에서 쓴다.
/// 기기를 바꾸면 처음부터 다시 쌓인다. 테스트 · 저장소 없는 환경에선 조용히 빈 기록.
abstract class HabitHistoryStore {
  /// 날짜(yyyy-MM-dd) → 습관 id → 했음(true) / 못 함(false).
  Future<Map<String, Map<String, bool>>> read();
  Future<void> write(Map<String, Map<String, bool>> days);

  /// 탈퇴: 모두 지운다 (계정을 구분하지 않는 기록이라 통째로).
  Future<void> clear();

  /// 그날 기록을 덮어쓰고 최근 [keepDays]일만 남긴다.
  Future<void> remember(String date, Map<String, bool> day, {int keepDays = 14}) async {
    try {
      final all = await read();
      all[date] = day;
      final keys = all.keys.toList()..sort();
      for (final k in keys.take((keys.length - keepDays).clamp(0, keys.length))) {
        all.remove(k);
      }
      await write(all);
    } catch (_) {}
  }
}

class MemoryHabitHistory extends HabitHistoryStore {
  final Map<String, Map<String, bool>> _v = {};
  @override
  Future<Map<String, Map<String, bool>>> read() async => {for (final e in _v.entries) e.key: {...e.value}};
  @override
  Future<void> write(Map<String, Map<String, bool>> days) async => _v
    ..clear()
    ..addAll(days);
  @override
  Future<void> clear() async => _v.clear();
}

/// 기기 저장 (이미 쓰는 flutter_secure_storage — 새 패키지 없음).
class SecureHabitHistory extends HabitHistoryStore {
  static const _s = FlutterSecureStorage();
  static const _key = 'habit.history';

  @override
  Future<Map<String, Map<String, bool>>> read() async {
    try {
      final raw = await _s.read(key: _key);
      if (raw == null) return {};
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in j.entries) e.key: {for (final h in (e.value as Map<String, dynamic>).entries) h.key: h.value as bool},
      };
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> write(Map<String, Map<String, bool>> days) async {
    try {
      await _s.write(key: _key, value: jsonEncode(days));
    } catch (_) {}
  }

  @override
  Future<void> clear() => _s.delete(key: _key);
}
