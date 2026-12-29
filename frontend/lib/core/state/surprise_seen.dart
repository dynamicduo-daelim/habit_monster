import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// "이 깜짝 퀘스트를 이미 알렸는지"를 기기에 기억하는 곳 (기획 2026-12-03-퀘스트-화면).
/// 서버는 푸시를 주지 않으므로 앱이 조회로 새 깜짝을 알아채고, 한 번 띄운 뒤에는 이 기록으로 다시 띄우지 않는다.
/// 값은 `날짜:퀘스트코드` 한 줄. 읽기 · 쓰기가 실패하면 "아직 안 알림"으로 본다 (놓치는 것보다 한 번 더 보이는 쪽이 낫다).
abstract class SurpriseSeenStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

class MemorySurpriseSeenStore implements SurpriseSeenStore {
  MemorySurpriseSeenStore([this._v]);
  String? _v;
  @override
  Future<String?> read() async => _v;
  @override
  Future<void> write(String value) async => _v = value;
  @override
  Future<void> clear() async => _v = null;
}

/// 기기 저장 (이미 쓰는 flutter_secure_storage — 새 패키지 없음).
class SecureSurpriseSeenStore implements SurpriseSeenStore {
  static const _s = FlutterSecureStorage();
  static const _key = 'quest.surprise.seen';
  @override
  Future<String?> read() => _s.read(key: _key);
  @override
  Future<void> write(String value) => _s.write(key: _key, value: value);
  @override
  Future<void> clear() => _s.delete(key: _key);
}

/// 알림 기록 창구. 테스트는 [store]를 [MemorySurpriseSeenStore]로 바꾼다.
class SurpriseSeen {
  static SurpriseSeenStore store = SecureSurpriseSeenStore();

  static String keyOf(String code, [DateTime? now]) {
    final t = now ?? DateTime.now();
    return '${t.year}-${t.month}-${t.day}:$code';
  }

  static Future<bool> isSeen(String code, [DateTime? now]) async {
    try {
      return await store.read() == keyOf(code, now);
    } catch (_) {
      return false;
    }
  }

  static Future<void> markSeen(String code, [DateTime? now]) async {
    try {
      await store.write(keyOf(code, now));
    } catch (_) {}
  }
}
