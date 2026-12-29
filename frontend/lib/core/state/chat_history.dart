import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 챗봇 말풍선 하나.
class ChatMessage {
  ChatMessage.bot(this.text, {this.reward, this.levelUp, DateTime? at, this.speciesId, this.level})
      : fromBot = true,
        at = at ?? DateTime.now();
  ChatMessage.me(this.text, {DateTime? at})
      : fromBot = false,
        reward = null,
        levelUp = null,
        at = at ?? DateTime.now();

  final bool fromBot;
  final String text;
  final DateTime at;

  /// 보상 칩 (예: 성실도 +20 · +20G).
  final String? reward;

  /// 카테고리 레벨업 칩.
  final String? levelUp;

  /// 말한 몬스터 (몬스터를 바꿔도 지난 말풍선은 그때 몬스터 얼굴로 보인다). 내 말은 null.
  String? speciesId;
  int? level;

  Map<String, Object?> toJson() => {
        'b': fromBot,
        't': text,
        'at': at.toIso8601String(),
        if (reward != null) 'r': reward,
        if (levelUp != null) 'l': levelUp,
        if (speciesId != null) 's': speciesId,
        if (level != null) 'v': level,
      };

  static ChatMessage fromJson(Map<String, dynamic> j) {
    final at = DateTime.parse(j['at'] as String);
    if (j['b'] != true) return ChatMessage.me(j['t'] as String, at: at);
    return ChatMessage.bot(j['t'] as String,
        at: at,
        reward: j['r'] as String?,
        levelUp: j['l'] as String?,
        speciesId: j['s'] as String?,
        level: j['v'] as int?);
  }
}

/// 한 계정의 지난 대화 (기획 2026-12-07-챗봇-이전-대화-보기). 휴대폰에만 두고 서버에는 보내지 않는다.
class ChatHistory {
  ChatHistory(this.store, this.userId, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const int keepDays = 30;
  static const int maxLines = 500;

  final ChatHistoryStore store;
  final String userId;
  final DateTime Function() _clock;

  Future<void> _writing = Future<void>.value();

  /// 보관 기간이 지난 것을 빼고, 최근 [maxLines]줄만.
  List<ChatMessage> trim(List<ChatMessage> all) {
    final from = _clock().subtract(const Duration(days: keepDays));
    final kept = [
      for (final m in all)
        if (m.at.isAfter(from)) m,
    ];
    return kept.length > maxLines ? kept.sublist(kept.length - maxLines) : kept;
  }

  /// 저장소를 못 읽으면 null — 그때는 덮어쓰면 안 된다. 내용이 깨졌으면 빈 목록(새로 쓴다).
  Future<List<ChatMessage>?> load() async {
    final String? raw;
    try {
      raw = await store.read(userId);
    } catch (_) {
      return null;
    }
    if (raw == null) return [];
    try {
      return trim([for (final e in jsonDecode(raw) as List) ChatMessage.fromJson(e as Map<String, dynamic>)]);
    } catch (_) {
      return [];
    }
  }

  /// 앞서 부른 저장이 끝난 뒤에 쓴다. 실패해도 대화는 계속된다.
  Future<void> save(List<ChatMessage> all) {
    final value = jsonEncode([for (final m in trim(all)) m.toJson()]);
    return _writing = _writing.then((_) => store.write(userId, value)).catchError((Object _) {});
  }
}

/// 지난 대화 보관함. 앱에선 기기 안전 저장소, 테스트 · 기본은 메모리.
abstract class ChatHistoryStore {
  Future<String?> read(String userId);
  Future<void> write(String userId, String value);

  /// 탈퇴: 그 계정의 대화만 지운다.
  Future<void> delete(String userId);
}

class MemoryChatHistoryStore implements ChatHistoryStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String userId) async => values[userId];

  @override
  Future<void> write(String userId, String value) async => values[userId] = value;

  @override
  Future<void> delete(String userId) async => values.remove(userId);
}

class SecureChatHistoryStore implements ChatHistoryStore {
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String userId) => _storage.read(key: 'chat_history.$userId');

  @override
  Future<void> write(String userId, String value) => _storage.write(key: 'chat_history.$userId', value: value);

  @override
  Future<void> delete(String userId) => _storage.delete(key: 'chat_history.$userId');
}

class ChatHistoryScope extends InheritedWidget {
  const ChatHistoryScope({super.key, required this.store, required super.child});

  final ChatHistoryStore store;

  /// 없으면 null — 그때는 지난 대화를 남기지 않는다 (위젯 테스트 등).
  static ChatHistoryStore? maybeRead(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ChatHistoryScope>()?.store;

  @override
  bool updateShouldNotify(ChatHistoryScope old) => store != old.store;
}
