import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/audio/bgm.dart';
import '../../core/constants/app_assets.dart';
import '../../core/auth/auth_service.dart';
import '../../core/constants/economy.dart';
import '../../core/state/chat_history.dart';
import '../../core/state/game_repository.dart';
import '../../core/state/game_state.dart';
import '../../core/state/study_timer.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../home/home_parts.dart' show DashedBorderPainter;
import '../home/purchase_popups.dart' show QuantityPopup;
import '../shell/game_action.dart';
import '../shell/main_shell.dart';
import 'chat_controller.dart';
import 'explore_view.dart';
import 'study_timer_view.dart';

/// 챗봇 탭: 메신저형 채팅방(대화 상대 고르기 + 습관 체크 대화 — 말로 답하기 AI 해석, D-57 + 탐색).
/// 공부 타이머는 채팅방 머리글의 타이머 아이콘으로 들어간다 (11-26 — [챗봇 | 공부 타이머] 칸을 없앰).
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.active = true, this.keyboardOpen, this.controllerBuilder});

  /// 챗봇 탭이 보이는 중인지 (탐색 화면 애니메이션 타이머용).
  final bool active;

  /// 자판이 올라와 있는지 (셸이 알려 준다. 없으면 이 화면의 MediaQuery로 본다).
  /// 올라와 있으면 대화 상대 줄을 얇게 해 대화가 보이게 한다 (11-12).
  final bool? keyboardOpen;

  /// 테스트나 AI 챗봇 연결 때 다른 [ChatController]를 넣을 수 있다.
  final ChatController Function(GameState state)? controllerBuilder;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  ChatController? _c;
  String? _partnerUid;

  /// 습관 목록이 바뀌었는지 보는 표시 (홈에서 습관을 추가 · 그만두면 묻던 질문을 처음부터 다시).
  String? _habitSig;
  static String _sigOf(GameState s) => s.habits.map((h) => h.id).join(',');
  final _scroll = ScrollController();

  /// 말로 답하기 입력칸 (AI 해석).
  final _text = TextEditingController();

  /// 0 = 채팅방, 1 = 공부 타이머 (머리글 아이콘으로 들어감).
  int _pane = 0;

  /// 셸에 알린 집중 모드 (위 · 아래 바 숨김).
  bool _focusMode = false;

  /// 앱 전체 타이머 (없으면 이 화면만의 타이머 — 위젯 테스트).
  late StudyTimer _timer;
  StudyTimer? _ownTimer;
  int _lastCount = 0;
  ChatStep? _lastStep;

  /// 셸에 부탁해 둔 이 탭의 곡 (탐색 곡 · 공부 소리 · null = 기본 챗봇 곡).
  BgmTrack? _music;

  /// 타이머 설정에서 소리를 고르면 2.5초 들려준다.
  BgmTrack? _preview;
  Timer? _previewTimer;
  bool _bobUp = false;
  Timer? _ticker;

  /// 성실볼 사기 팝업 (탐색을 다 썼는데 볼이 없을 때).
  bool _buyingBall = false;

  /// 대화 상대 고르기 창 (채팅방 위 프로필을 누르면, 11-12).
  bool _picking = false;

  ValueNotifier<int>? _timerRequests;

  void _showTimer() {
    if (mounted) setState(() => _pane = 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _timerRequests = MainShell.maybeOf(context)?.timerRequests?..addListener(_showTimer);
    final s = GameScope.read(context);
    final repo = GameRepositoryScope.of(context);
    _timer = StudyTimerScope.maybeOf(context) ?? (_ownTimer ??= StudyTimer());
    if (repo case final TimerRemote remote) _timer.remote = remote;
    final shell = MainShell.maybeOf(context);
    _timer.onRemoteFail = () => shell?.toast('서버에 연결하지 못해 타이머가 퀘스트에 반영 안 될 수 있어요');
    final store = ChatHistoryScope.maybeRead(context);
    final userId = AuthScope.maybeRead(context)?.session?.userId;
    final history = store == null || userId == null ? null : ChatHistory(store, userId);
    _c = (widget.controllerBuilder ??
        (st) => ChatController(
            state: st, repository: repo, history: history, timerMinutes: (id) => _timer.todayMinutes(id)))(s)
      ..addListener(_onChange);
    _partnerUid = s.chatPartnerUid;
    _habitSig = _sigOf(s);
    _c!.start();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant ChatScreen old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _syncTicker();
  }

  void _syncTicker() {
    _ticker?.cancel();
    if (!widget.active) return;
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() => _bobUp = !_bobUp);
    });
  }

  void _onChange() {
    if (!mounted) return;
    setState(() {});
    final n = _c!.messages.length;
    final step = _c!.step;
    // 새 메시지가 오거나 탐색에서 돌아오면 맨 아래로.
    if (n != _lastCount || step != _lastStep) {
      _lastCount = n;
      _lastStep = step;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // 거꾸로 쌓는 목록이라 0이 맨 아래(최신 메시지)
        if (_scroll.hasClients) _scroll.jumpTo(0);
      });
    }
  }

  @override
  void dispose() {
    _timerRequests?.removeListener(_showTimer);
    _ticker?.cancel();
    _previewTimer?.cancel();
    _c?.removeListener(_onChange);
    _c?.dispose();
    _scroll.dispose();
    _text.dispose();
    _ownTimer?.dispose();
    super.dispose();
  }

  /// 대화 상대 바꾸기: 화면은 바로 바꾸고, 서버에도 알린다 (`PUT /me/partner` — 홈 교감 창과 같음).
  /// 서버 AI(해석 · 대사 · 자유 대화)는 서버에 저장된 대화 상대의 성격으로 말해서, 알리지 않으면 예전 몬스터로 말한다 (11-16 버그).
  /// 서버가 거절하면 원래 상대로 되돌린다 (오류 문구는 [runGameAction]이 띄움).
  Future<void> _pickPartner(GameState s, String uid) async {
    if (uid == s.chatPartnerUid) return;
    final m = s.monsterByUid(uid);
    if (m == null) return;
    final before = s.chatPartnerUid;
    s.chatPartnerUid = uid;
    s.touch(); // 아래 build에서 대화 상대 변경을 보고 대화를 다시 시작한다.
    final ok = await runGameAction(context, (r) async {
      await r.setPartner(m);
      return true;
    });
    if (ok != true && mounted && s.chatPartnerUid == uid) {
      s.chatPartnerUid = before;
      s.touch();
    }
  }

  /// "얼마나 했어?" 칸: 숫자만이면(`30`, `1.5`) 바로 기록, 글이 섞이면(`30분 뛰었어`) 말로 답하기(AI 해석)로.
  Future<void> _sendText() async {
    final t = _text.text;
    if (t.trim().isEmpty) return;
    _text.clear();
    await _c!.sendText(t);
  }

  @override
  Widget build(BuildContext context) {
    final s = GameScope.of(context);
    final c = _c!;
    // 탐색 중엔 탐색 곡, 공부 타이머로 집중하는 동안엔 공부 소리, 아니면 챗봇 곡 (그리기가 끝난 뒤 셸에 알린다).
    // 집중 → 쉬는 시간은 시간만 흘러 바뀌므로 0.5초마다 다시 그릴 때([_ticker]) 같이 본다.
    final exploring = c.step == ChatStep.explore;
    final focusing = _timer.running && _timer.phase == StudyPhase.focus;
    final music = _preview ?? (exploring ? BgmTrack.explore : (focusing ? _timer.sound.track : null));
    if (music != _music) {
      _music = music;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) MainShell.maybeOf(context)?.setMusicOverride(MainShell.chatTab, music);
      });
    }
    // 홈 교감 창에서 "대화 상대로"를 눌렀거나 여기서 바꿨으면 대화를 새로 시작.
    if (s.chatPartnerUid != _partnerUid) {
      _partnerUid = s.chatPartnerUid;
      WidgetsBinding.instance.addPostFrameCallback((_) => c.start());
    }
    // 질문하던 중에 습관 목록이 바뀌면 순서가 어긋나므로 처음부터 다시 묻는다.
    final sig = _sigOf(s);
    if (sig != _habitSig) {
      _habitSig = sig;
      if (c.step == ChatStep.yesNo || c.step == ChatStep.amount) {
        WidgetsBinding.instance.addPostFrameCallback((_) => c.start());
      }
    }
    // 타이머 집중 모드 (12-07) · 탐색 화면 (12-08): 셸의 위 · 아래 바를 숨기고 그 화면만 꽉 차게.
    final focusMode = _pane == 1 || exploring;
    if (focusMode != _focusMode) {
      _focusMode = focusMode;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) MainShell.maybeOf(context)?.setFocusMode(MainShell.chatTab, focusMode);
      });
    }
    _syncBack();
    final keyboard = widget.keyboardOpen ?? MediaQuery.viewInsetsOf(context).bottom > 0;
    return Stack(
      children: [
        Column(
          children: [
            if (_pane == 1 && c.step != ChatStep.explore)
              Expanded(
                child: StudyTimerView(
                  timer: _timer,
                  onSaved: (m) {
                    if (m > 0) {
                      MainShell.maybeOf(context)?.toast('$m분을 기록했어요');
                      GameScope.read(context).noteTimerUsed(); // 시연 퀘스트 "타이머 한 번 쓰기" (서버는 타이머 기록으로 셈)
                    }
                  },
                  onGoChat: () => setState(() => _pane = 0),
                  onClose: () => setState(() => _pane = 0),
                  onPreview: (track) {
                    _previewTimer?.cancel();
                    setState(() => _preview = track);
                    _previewTimer = Timer(const Duration(milliseconds: 2500), () {
                      if (mounted) setState(() => _preview = null);
                    });
                  },
                ),
              )
            else ...[
              // 탐색 중엔 대화 상대 머리글을 빼고 탐색 화면이 자기 머리줄을 그린다 (12-08)
              if (c.step != ChatStep.explore) _roomHeader(s, c, compact: keyboard),
              Expanded(
                child: c.step == ChatStep.explore
                    ? ExploreView(key: _explore, controller: c, bobUp: _bobUp, onNeedBall: _openBallShop)
                    : Column(
                        children: [
                          Expanded(child: ColoredBox(color: AppColors.chatRoomBg, child: _messages(c))),
                          _dock(s, c),
                        ],
                      ),
              ),
            ],
          ],
        ),
        if (_picking)
          Positioned.fill(
            child: _PartnerPicker(
              monsters: [for (final m in s.monsters.where((m) => m.uid != c.hiddenMonsterUid)) m],
              currentUid: s.chatPartnerUid,
              onPick: (uid) {
                setState(() => _picking = false);
                _pickPartner(s, uid);
              },
              onClose: () => setState(() => _picking = false),
            ),
          ),
        if (_buyingBall)
          Positioned.fill(
            child: QuantityPopup(
              item: Catalog.seongsilBall,
              onCancel: () => setState(() => _buyingBall = false),
              onBuy: (n) => _buyBalls(s, n),
            ),
          ),
      ],
    );
  }

  void _openBallShop() => setState(() => _buyingBall = true);

  final _explore = GlobalKey<ExploreViewState>();

  /// 뒤로가기로 닫을 맨 위 창 하나 (#47): 성실볼 사기 → 대화 상대 → 탐색 → 공부 타이머. 대화만 보이면 null.
  VoidCallback? get _topLayer {
    if (_buyingBall) return () => setState(() => _buyingBall = false);
    if (_picking) return () => setState(() => _picking = false);
    if (_c!.step == ChatStep.explore) return () => _explore.currentState?.back();
    if (_pane == 1) return () => setState(() => _pane = 0);
    return null;
  }

  void _back() => _topLayer?.call();

  /// 닫을 창이 있는지 셸에 알린다 (그리기가 끝난 뒤).
  bool _hasLayer = false;
  void _syncBack() {
    final has = _topLayer != null;
    if (has == _hasLayer) return;
    _hasLayer = has;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) MainShell.maybeOf(context)?.setBackHandler(MainShell.chatTab, has ? _back : null);
    });
  }

  /// 그 자리에서 성실볼을 산다. 산 볼은 바로 성실볼 버튼으로 쓸 수 있다.
  Future<void> _buyBalls(GameState s, int n) async {
    final ok = await runGameAction(context, (r) => r.buy(Catalog.seongsilBall, count: n));
    if (ok != true || !mounted) return;
    setState(() => _buyingBall = false);
    MainShell.of(context).toast('성실볼 $n개를 샀어요 · 던질 수 있어요!');
  }

  /// 채팅방 머리글: 대화 상대 프로필 · 이름(누르면 옆으로 밀어 고르는 창, 11-12) + 오른쪽 공부 타이머 아이콘(11-26).
  /// [compact]: 자판이 올라온 동안 얇게.
  Widget _roomHeader(GameState s, ChatController c, {bool compact = false}) {
    final p = c.partner;
    final sp = p == null ? null : Catalog.speciesById(p.speciesId);
    final box = compact ? 30.0 : 40.0;
    return Container(
      padding: EdgeInsets.fromLTRB(12, compact ? 5 : 8, 10, compact ? 5 : 8),
      decoration: const BoxDecoration(
        color: AppColors.chatHeaderBg,
        border: Border(bottom: BorderSide(color: AppColors.chatHeaderLine, width: 1.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: '대화 상대 바꾸기',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: s.monsters.isEmpty ? null : () => setState(() => _picking = true),
                child: Row(
                  children: [
                    _Avatar(asset: sp == null ? AppAssets.seongsilBall : sp.assetAt(p!.level), size: box),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(sp?.name ?? '대화 상대 없음',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.chatInk)),
                              ),
                              const SizedBox(width: 2),
                              const Icon(Icons.keyboard_arrow_down, size: 18, color: AppColors.chatInkSoft),
                            ],
                          ),
                          if (!compact && p != null)
                            Text('Lv.${p.level} · 호감도 ${p.affection}/${Economy.maxAffection}',
                                style: const TextStyle(fontSize: 10.5, color: AppColors.chatInkSoft)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (c.step == ChatStep.done) ...[_exploreButton(s, c, compact), const SizedBox(width: 8)],
          if (c.step != ChatStep.explore) _timerButton(compact),
        ],
      ),
    );
  }

  /// 머리글 탐색 버튼 (12-08 시안 A — 입력칸 위 큰 노란 버튼 대신): 금색 나침반 + 남은 횟수 빨간 숫자.
  /// 체크인을 마친 뒤에만 보인다. 다 썼으면 흐리게, 누르면 안내만.
  Widget _exploreButton(GameState s, ChatController c, bool compact) {
    final left = s.encountersLeft;
    final size = compact ? 36.0 : 44.0;
    return Semantics(
      button: true,
      label: left > 0 ? '탐색하기 ($left회 남음)' : '오늘 탐색을 다 했어요',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: left > 0 ? c.explore : () => MainShell.maybeOf(context)?.toast('오늘 탐색을 다 했어요'),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: left > 0 ? AppColors.gold : AppColors.chatBotBubble,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: left > 0 ? AppColors.purpleDeep : AppColors.chatHeaderLine, width: 2),
              ),
              child: Icon(Icons.explore_outlined,
                  size: compact ? 20 : 24, color: left > 0 ? AppColors.purpleDeep : AppColors.chatInkSoft),
            ),
            if (left > 0)
              Positioned(
                right: -6,
                top: -6,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.red,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: AppColors.white, width: 2),
                  ),
                  child: Text('$left',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.white)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 머리글 오른쪽 공부 타이머 아이콘. 재는 중이면 빨간 점.
  Widget _timerButton(bool compact) {
    final size = compact ? 36.0 : 44.0;
    return Semantics(
      button: true,
      label: _timer.running ? '집중 타이머 (재는 중)' : '집중 타이머',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _pane = 1),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.chatBotBubble,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.chatHeaderLine, width: 1.5),
              ),
              child: Icon(Icons.timer_outlined, size: compact ? 20 : 24, color: AppColors.chatInk),
            ),
            if (_timer.running)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: AppColors.orange,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.chatBotBubble, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _messages(ChatController c) {
    final p = c.partner;
    final msgs = [...c.past, ...c.messages];
    // 말풍선의 몬스터: 그때 말한 몬스터, 모르면 지금 대화 상대
    (String, String) speaker(ChatMessage? m) {
      final id = m?.speciesId ?? p?.speciesId;
      if (id == null) return (AppAssets.seongsilBall, '');
      final sp = Catalog.speciesById(id);
      return (sp.assetAt(m?.level ?? p?.level ?? 1), sp.name);
    }

    bool sameDay(DateTime a, DateTime b) => DateUtils.isSameDay(a, b);
    // 두 말풍선이 이어지는 말인지: 같은 날 · 같은 쪽 · 같은 몬스터
    bool joined(ChatMessage a, ChatMessage b) =>
        a.fromBot == b.fromBot && a.speciesId == b.speciesId && sameDay(a.at, b.at);
    // 메신저처럼: 이어서 말하면 프로필 · 이름은 첫 말풍선에만, 시간은 마지막 말풍선에만. 날이 바뀌면 날짜 줄.
    final items = <Widget>[
      if (msgs.isEmpty) _DayDivider(date: DateTime.now()),
      for (var i = 0; i < msgs.length; i++) ...[
        if (i == 0 || !sameDay(msgs[i - 1].at, msgs[i].at))
          Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 16), child: _DayDivider(date: msgs[i].at)),
        Padding(
          padding: EdgeInsets.only(top: i > 0 && joined(msgs[i - 1], msgs[i]) ? 4 : 12),
          child: _Bubble(
            message: msgs[i],
            avatar: speaker(msgs[i]).$1,
            name: speaker(msgs[i]).$2,
            showProfile: msgs[i].fromBot && (i == 0 || !joined(msgs[i - 1], msgs[i])),
            time: i == msgs.length - 1 || !joined(msgs[i], msgs[i + 1]) ? msgs[i].at : null,
          ),
        ),
      ],
      if (c.busy)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: _TypingBubble(avatar: speaker(null).$1, showProfile: msgs.isEmpty || !msgs.last.fromBot),
        ),
    ];
    // reverse: 최신 메시지가 항상 아래에 붙어 있다 (메시지 높이가 달라도 스크롤 위치를 계산할 필요 없음).
    return ListView(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
      children: items.reversed.toList(),
    );
  }

  Widget _dock(GameState s, ChatController c) {
    final Widget content;
    switch (c.step) {
      case ChatStep.idle:
        content = _GoldButton(label: '오늘 습관 체크 시작', onTap: c.start);
      case ChatStep.yesNo:
      case ChatStep.amount:
        // 체크인 대화에 집중: 추천 답장 칩 + 입력칸만 (11-26 — 칩을 누르면 바로 보낸다)
        content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_replyChips(c), const SizedBox(height: 8), _textRow(c)],
        );
      case ChatStep.done:
      case ChatStep.explore:
        // 체크인을 마친 뒤: 탐색은 머리글 나침반 버튼으로 (12-08 — 입력칸 위 큰 버튼은 뺌), 다시 체크는 작은 글자로
        content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (s.checkedInToday)
              Align(
                alignment: Alignment.centerRight,
                child: Semantics(
                  button: true,
                  label: '다시 체크',
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: c.recheck,
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(12, 8, 4, 4),
                      child: Text('기록 고치기 (다시 체크)',
                          style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.chatInkSoft,
                              decoration: TextDecoration.underline,
                              decorationColor: AppColors.chatInkSoft)),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 6),
            _replyChips(c),
            const SizedBox(height: 8),
            _textRow(c),
          ],
        );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
      decoration: const BoxDecoration(
        color: AppColors.chatDockBg,
        border: Border(top: BorderSide(color: AppColors.chatDockLine, width: 1.5)),
      ),
      child: AbsorbPointer(absorbing: c.busy, child: content),
    );
  }

  /// 입력칸 위 추천 답장 칩 (11-26): 누르면 그 말을 바로 보낸다.
  /// 했어? → 했어 · 못 했어 / 얼마나? → 목표만큼 · 절반 · 못 했어 / 체크 끝 → 몬스터에게 건넬 말.
  Widget _replyChips(ChatController c) {
    final m = c.currentMeasure;
    final h = c.currentHabit;
    String n(double v) => formatNum(v);
    final List<String> replies = switch (c.step) {
      ChatStep.yesNo => const ['했어!', '못 했어'],
      ChatStep.amount when m != null && h != null && !m.isOX => [
          '${n(h.target)}${m.unit} 했어',
          '${n((h.target / 2 * 10).roundToDouble() / 10)}${m.unit} 했어',
          '목표보다 더 했어',
          '못 했어',
        ],
      ChatStep.amount => const ['했어!', '못 했어'],
      _ => const ['오늘 어땠어?', '칭찬해 줘!', '내일도 같이 하자'],
    };
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final r in [if (c.rechecking) '다시 체크 그만하기', ...replies]) ...[
            Semantics(
              button: true,
              label: '$r 보내기',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: c.busy ? null : () => r == '목표보다 더 했어' ? c.sendMore() : c.sendText(r),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.chatBotBubble,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.chatDockLine, width: 1.5),
                  ),
                  child: Text(r, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.chatInk)),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  /// 말로 답하기: "아침에 30분 뛰었어"처럼 쓰면 AI가 알아듣는다 (서버 모드). 시연 모드는 숫자만 읽는다.
  Widget _textRow(ChatController c) {
    final unit = c.step == ChatStep.amount ? c.currentMeasure?.unit ?? '' : '';
    final p = c.partner;
    final talking = c.step == ChatStep.done;
    final hint = talking
        ? '${p == null ? '루틴몬' : Catalog.speciesById(p.speciesId).name}에게 말 걸기'
        : (unit.isEmpty ? '메시지 보내기 (예: 했어 / 못 했어)' : '메시지 보내기 (예: 30$unit 했어)');
    return Row(
      children: [
        Expanded(
          child: _PillField(
            child: Semantics(
              label: talking ? '몬스터에게 말 걸기' : '말로 답하기',
              child: TextField(
                controller: _text,
                maxLength: 300,
                cursorColor: AppColors.chatInk,
                textInputAction: TextInputAction.send,
                style: const TextStyle(fontSize: 14, color: AppColors.chatInk),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  counterText: '',
                  contentPadding: EdgeInsets.zero,
                  hintText: hint,
                  hintStyle: const TextStyle(color: AppColors.chatHint, fontSize: 12.5),
                ),
                onSubmitted: (_) => _sendText(),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _SendButton(label: '보내기', onTap: _sendText),
      ],
    );
  }
}

/// 메신저형 말풍선. 상대(몬스터)는 왼쪽 — 이어지는 말의 첫 줄에만 프로필 · 이름, 나는 오른쪽.
/// [time]은 이어지는 말의 마지막 말풍선 옆에만 붙는다.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.avatar, required this.name, this.showProfile = true, this.time});
  final ChatMessage message;
  final String avatar;
  final String name;
  final bool showProfile;
  final DateTime? time;

  static const double _avatarSize = 36;

  @override
  Widget build(BuildContext context) {
    final bot = message.fromBot;
    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: bot ? AppColors.chatBotBubble : AppColors.chatMeBubble,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(bot && showProfile ? 4 : 14),
          topRight: Radius.circular(bot ? 14 : 4),
          bottomLeft: const Radius.circular(14),
          bottomRight: const Radius.circular(14),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message.text, style: const TextStyle(fontSize: 14, height: 1.55, color: AppColors.chatInk)),
          if (message.reward != null) ...[
            const SizedBox(height: 7),
            Container(
              decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(6)),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              child: Text(message.reward!, style: const TextStyle(fontSize: 11, color: AppColors.night)),
            ),
          ],
          if (message.levelUp != null) ...[
            const SizedBox(height: 7),
            CustomPaint(
              foregroundPainter: const DashedBorderPainter(color: AppColors.purple, dash: 5, gap: 3),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                child: Text(message.levelUp!, style: const TextStyle(fontSize: 11, color: AppColors.purple)),
              ),
            ),
          ],
        ],
      ),
    );
    final timeText =
        time == null ? null : Text(_clock(time!), style: const TextStyle(fontSize: 9.5, color: AppColors.chatInkSoft));
    return LayoutBuilder(builder: (context, box) {
      final maxW = box.maxWidth * 0.68;
      final line = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!bot && timeText != null) ...[timeText, const SizedBox(width: 5)],
          Flexible(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxW), child: bubble)),
          if (bot && timeText != null) ...[const SizedBox(width: 5), timeText],
        ],
      );
      if (!bot) return Align(alignment: Alignment.centerRight, child: line);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showProfile) _Avatar(asset: avatar, size: _avatarSize) else const SizedBox(width: _avatarSize),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showProfile && name.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 4),
                    child: Text(name, style: const TextStyle(fontSize: 11.5, color: AppColors.chatInkSoft)),
                  ),
                line,
              ],
            ),
          ),
        ],
      );
    });
  }

  /// 메신저식 시각: 오전 9:05 / 오후 2:13.
  static String _clock(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '${t.hour < 12 ? '오전' : '오후'} $h:${t.minute.toString().padLeft(2, '0')}';
  }
}

/// 둥근 네모 프로필 (채팅방 머리글 · 말풍선).
class _Avatar extends StatelessWidget {
  const _Avatar({required this.asset, required this.size});
  final String asset;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.1),
      decoration: BoxDecoration(
        color: AppColors.chatBotBubble,
        borderRadius: BorderRadius.circular(size * 0.38),
      ),
      child: PixelImage(asset),
    );
  }
}

/// 메시지 맨 위 날짜 줄.
class _DayDivider extends StatelessWidget {
  const _DayDivider({required this.date});
  final DateTime date;

  static const _weekdays = ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'];

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.chatDayPill,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text('${date.year}년 ${date.month}월 ${date.day}일 ${_weekdays[date.weekday - 1]}',
            style: const TextStyle(fontSize: 10.5, color: AppColors.chatBotBubble)),
      ),
    );
  }
}

/// 알약 모양 입력칸 틀.
class _PillField extends StatelessWidget {
  const _PillField({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.chatInputBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: child,
    );
  }
}

/// 입력칸 옆 보내기 버튼.
class _SendButton extends StatelessWidget {
  const _SendButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 42),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: AppColors.chatMeBubble,
            borderRadius: BorderRadius.circular(999),
          ),
          child:
              Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.chatInk)),
        ),
      ),
    );
  }
}

/// 대화 상대 고르기: 아래에서 올라오는 창. 양옆으로 밀어 고르고 버튼으로 바꾼다 (11-12).
class _PartnerPicker extends StatefulWidget {
  const _PartnerPicker({required this.monsters, required this.currentUid, required this.onPick, required this.onClose});
  final List<OwnedMonster> monsters;
  final String? currentUid;
  final ValueChanged<String> onPick;
  final VoidCallback onClose;

  @override
  State<_PartnerPicker> createState() => _PartnerPickerState();
}

class _PartnerPickerState extends State<_PartnerPicker> {
  late int _index = math.max(0, widget.monsters.indexWhere((m) => m.uid == widget.currentUid));
  late final _page = PageController(viewportFraction: 0.44, initialPage: _index);

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ms = widget.monsters;
    final sel = ms[_index.clamp(0, ms.length - 1)];
    final selName = Catalog.speciesById(sel.speciesId).name;
    final isCurrent = sel.uid == widget.currentUid;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(onTap: widget.onClose, child: const ColoredBox(color: AppColors.scrim)),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            padding: const EdgeInsets.fromLTRB(0, 10, 0, 14),
            decoration: const BoxDecoration(
              color: AppColors.nightPanel,
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
              border: Border(top: BorderSide(color: AppColors.purple, width: 3)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 40, height: 4, color: AppColors.sheetHandle),
                const SizedBox(height: 10),
                const Text('누구랑 이야기할까?',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.text)),
                const SizedBox(height: 2),
                const Text('← 옆으로 밀어서 고르기 →', style: TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                const SizedBox(height: 10),
                SizedBox(
                  height: 190,
                  child: PageView.builder(
                    controller: _page,
                    itemCount: ms.length,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (context, i) => AnimatedBuilder(
                      animation: _page,
                      builder: (context, child) {
                        final page =
                            _page.hasClients && _page.position.haveDimensions ? _page.page! : _index.toDouble();
                        final t = (1 - (page - i).abs()).clamp(0.0, 1.0);
                        return Transform.scale(
                            scale: 0.84 + 0.16 * t, child: Opacity(opacity: 0.45 + 0.55 * t, child: child));
                      },
                      child: _card(ms[i], i),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < ms.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        width: i == _index ? 14 : 6,
                        height: 6,
                        color: i == _index ? AppColors.gold : AppColors.nightLine2,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _GoldButton(
                    label: isCurrent ? '지금 ${withWa(selName)} 이야기 중' : '${withWa(selName)} 대화하기',
                    onTap: () => isCurrent ? widget.onClose() : widget.onPick(sel.uid),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(OwnedMonster m, int i) {
    final sp = Catalog.speciesById(m.speciesId);
    final on = m.uid == widget.currentUid;
    return Semantics(
      button: true,
      selected: on,
      label: '${withWa(sp.name)} 대화',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => _page.animateToPage(i, duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 5),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: AppColors.nightRaised,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: on ? AppColors.gold : AppColors.purple, width: 2),
          ),
          child: Column(
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: AppColors.purpleDeep, borderRadius: BorderRadius.circular(10)),
                  child: PixelImage(sp.assetAt(m.level)),
                ),
              ),
              const SizedBox(height: 7),
              Text(sp.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.text)),
              const SizedBox(height: 2),
              Text('Lv.${m.level} · ♥ ${m.affection}',
                  style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 금색 버튼 (밝은 테두리 + 오른쪽 아래 그림자).
class _GoldButton extends StatelessWidget {
  const _GoldButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 46),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.gold,
            border: Border.all(color: AppColors.goldLight, width: 3),
            boxShadow: const [BoxShadow(color: AppColors.ink, offset: Offset(4, 4))],
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.night)),
        ),
      ),
    );
  }
}

/// 어두운 보조 버튼 ("못 했어").

/// 몬스터가 답을 쓰는 중: 흰 말풍선 안에서 점 세 개가 차례로 통통 튄다 (메신저 "입력 중", 11-26).
class _TypingBubble extends StatefulWidget {
  const _TypingBubble({required this.avatar, required this.showProfile});
  final String avatar;
  final bool showProfile;

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '입력 중',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showProfile) _Avatar(asset: widget.avatar, size: _Bubble._avatarSize) else const SizedBox(width: _Bubble._avatarSize),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.chatBotBubble,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(widget.showProfile ? 4 : 14),
                topRight: const Radius.circular(14),
                bottomLeft: const Radius.circular(14),
                bottomRight: const Radius.circular(14),
              ),
            ),
            child: AnimatedBuilder(
              animation: _a,
              builder: (context, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Transform.translate(
                      // 점마다 0.2씩 늦게: 사인 곡선의 위쪽 반만 써서 "톡" 튀어 오른다
                      offset: Offset(0, -4 * math.max(0, math.sin(2 * math.pi * (_a.value - i * 0.2)))),
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(color: AppColors.chatInkSoft, shape: BoxShape.circle),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
