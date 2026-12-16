import 'package:flutter/material.dart';

import '../../core/api/api_exception.dart';
import '../../core/state/game_repository.dart';
import '../../core/state/game_state.dart';
import 'routinemon_loading.dart';

/// 서버 모드에서 홈을 그리기 전에 내 데이터를 불러온다 (결정 D-40).
/// 게임 상태가 아직 비어 있으면([GameState.loaded]가 false) 불러오는 동안 로딩 화면, 실패하면 "다시 시도".
/// 서버 없이 쓰는 샘플 상태는 처음부터 불러온 것으로 치므로 바로 [child]를 그린다.
class GameLoader extends StatefulWidget {
  const GameLoader({super.key, required this.child});

  final Widget child;

  @override
  State<GameLoader> createState() => _GameLoaderState();
}

class _GameLoaderState extends State<GameLoader> {
  bool _loading = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!GameScope.read(context).loaded && !_loading && _error == null) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await GameRepositoryScope.of(context).load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (GameScope.of(context).loaded) return widget.child;
    // 루틴몬이 차례로 깨어나는 로딩 화면 (12-08)
    return RoutinemonLoading(error: _error, onRetry: _load);
  }
}
