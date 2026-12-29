import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/audio/bgm.dart';
import '../../core/auth/auth_service.dart';
import '../../core/constants/economy.dart';
import '../../core/state/game_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/help_button.dart';
import '../../core/widgets/pixel_icon.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../core/widgets/popup_card.dart';
import '../../data/catalog.dart';
import '../../data/pixel_icons.dart';
import '../auth/auth_gate.dart';
import '../chat/chat_screen.dart';
import '../dex/dex_screen.dart';
import '../habits/habits_screen.dart';
import '../home/home_screen.dart';
import '../stats/stats_screen.dart';
import '../tutorial/tutorial_overlay.dart';
import '../../core/state/unlocks.dart';
import '../../core/utils/format.dart';
import 'game_action.dart';
import 'withdraw_popup.dart';
import '../../core/theme/app_theme.dart';

/// 상단 바(날짜 · 탐색 · 골드 · 성실볼) + 본문 + 하단 탭 5개.
///
/// 하위 화면에서 `MainShell.of(context)`로 탭 이동([MainShellState.goTab])과
/// 토스트([MainShellState.toast])를 쓸 수 있다.
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.showTutorial = false, this.initialTab = todayTab});

  /// 온보딩을 막 끝내고 처음 들어왔으면 튜토리얼부터 보여준다 (필드 탭에서).
  final bool showTutorial;

  /// 처음 보이는 탭 (기본: 오늘).
  final int initialTab;

  // 아래 탭: 오늘 · 챗봇 · 필드 · 도감 · 통계 — 처음 화면은 습관 중심의 "오늘", 가운데가 필드(옛 홈) (11-26 피드백 12, D-99)
  static const int todayTab = 0;
  static const int chatTab = 1;
  static const int homeTab = 2; // 필드 (옛 홈 화면)
  static const int dexTab = 3;
  static const int statsTab = 4;

  /// 예전 이름 — 습관 리스트는 이제 "오늘" 탭.
  static const int habitsTab = todayTab;

  static MainShellState of(BuildContext context) => context.findAncestorStateOfType<MainShellState>()!;

  /// 셸 밖(단독 테스트 등)에서도 안전하게.
  static MainShellState? maybeOf(BuildContext context) => context.findAncestorStateOfType<MainShellState>();

  @override
  State<MainShell> createState() => MainShellState();
}

class MainShellState extends State<MainShell> {
  late int _tab = widget.showTutorial ? MainShell.homeTab : widget.initialTab;

  /// 홈 밖에서 상점을 열어 달라는 요청 (상단 바의 성실볼 칩, 11-26). 홈 화면이 듣고 상점을 연다.
  final shopRequests = ValueNotifier<int>(0);

  /// 챗봇 탭의 공부 타이머를 열어 달라는 요청 (퀘스트 "타이머 한 번 쓰기"의 가기). 챗봇 화면이 듣는다.
  final timerRequests = ValueNotifier<int>(0);

  /// 챗봇 탭으로 가서 공부 타이머를 연다.
  void openTimer() {
    goTab(MainShell.chatTab);
    timerRequests.value++;
  }

  /// 홈 탭으로 가서 상점을 연다.
  void openShop() {
    goTab(MainShell.homeTab);
    shopRequests.value++;
  }
  String? _toastText;
  bool _toastCoin = false;
  Timer? _toastTimer;

  static const _tabs = ['홈', '챗봇', '필드', '도감', '통계'];

  /// 탭 순서 → `PixelIcons.nav`(시안 순서: 홈 · 챗봇 · 통계 · 도감 · 목표)의 아이콘 번호. 습관 탭은 목표 탭의 체크리스트 아이콘을 물려받았다.
  static const _tabIcons = [0, 1, 5, 3, 2]; // 홈 = 집, 필드 = 새싹 (11-27 홈 개편)

  /// 탭 안에서 잠깐 바꾸는 곡 (홈의 상점 → 상점 곡, 챗봇의 탐색 → 탐색 곡).
  final Map<int, BgmTrack> _musicOverrides = {};

  void goTab(int i) {
    setState(() => _tab = i);
    _syncMusic();
  }

  /// 상단 바를 잠깐 숨긴 탭 (홈의 교감 창이 화면 위 끝까지 차게, 11-12).
  final Set<int> _topBarHidden = {};

  /// [tab] 안의 화면이 상단 바를 숨기거나(true) 되돌린다(false). 그 탭이 보일 때만 숨는다.
  void setTopBarHidden(int tab, bool hidden) {
    if (_topBarHidden.contains(tab) == hidden || !mounted) return;
    setState(() => hidden ? _topBarHidden.add(tab) : _topBarHidden.remove(tab));
  }

  /// 아래 탭 줄까지 숨긴 탭 (공부 타이머 집중 모드, 12-07). 상단 바도 같이 숨긴다.
  final Set<int> _focusMode = {};

  /// [tab] 안의 화면이 위 · 아래 바를 모두 숨기거나(true) 되돌린다(false) — 타이머 집중 모드.
  void setFocusMode(int tab, bool on) {
    if (_focusMode.contains(tab) == on || !mounted) return;
    setState(() => on ? _focusMode.add(tab) : _focusMode.remove(tab));
  }

  /// 창이 열려 있는 탭 → 뒤로가기를 누르면 맨 위 창 하나를 닫는 함수 (#47).
  /// 탭 다섯 개가 늘 떠 있어서 화면마다 막지 않고 여기 한 곳에서 보이는 탭의 것만 부른다.
  final Map<int, VoidCallback> _backHandlers = {};

  /// [tab]에 닫을 창이 생겼으면 닫는 함수, 다 닫혔으면 null.
  void setBackHandler(int tab, VoidCallback? handler) {
    if (_backHandlers[tab] == handler || !mounted) return;
    setState(() => handler == null ? _backHandlers.remove(tab) : _backHandlers[tab] = handler);
  }

  void _endTutorial() {
    setState(() => _tutorial = false);
    _nextCelebration();
  }

  void _endSpotlight() {
    setState(() => _spotlight = null);
    _nextCelebration();
  }

  /// 지금 뒤로가기가 할 일 (위에 뜬 안내 → 보이는 탭의 창). 닫을 게 없으면 null = 앱을 나간다.
  VoidCallback? get _onBack {
    if (_spotlight != null) return _endSpotlight;
    if (_tutorial) return _endTutorial;
    return _backHandlers[_tab];
  }

  /// [tab] 안의 화면이 곡을 바꾸거나(track) 되돌린다(null). 그 탭이 보일 때만 들린다.
  void setMusicOverride(int tab, BgmTrack? track) {
    if (_musicOverrides[tab] == track) return;
    if (track == null) {
      _musicOverrides.remove(tab);
    } else {
      _musicOverrides[tab] = track;
    }
    _syncMusic();
  }

  /// 챗봇 탭은 챗봇 곡, 나머지 탭은 홈 필드 곡.
  void _syncMusic() {
    if (!mounted) return;
    final base = _tab == MainShell.chatTab ? BgmTrack.chat : BgmTrack.home;
    BgmScope.read(context).play(_musicOverrides[_tab] ?? base);
  }

  // ---------- 튜토리얼 ----------
  late bool _tutorial = widget.showTutorial;
  final _walletKey = GlobalKey();
  final _monsterKeys = [for (var i = 0; i < Economy.fieldCapacity; i++) GlobalKey()];
  final _iconsKey = GlobalKey();
  final _tabKeys = [for (var i = 0; i < _tabs.length; i++) GlobalKey()];

  /// 홈으로 돌아가 튜토리얼을 처음부터 보여준다 (설정의 "다시 보기").
  void startTutorial() {
    goTab(MainShell.homeTab);
    setState(() => _tutorial = true);
  }

  List<TutorialStep> get _tutorialSteps {
    final field = _isOpen(Feature.field);
    return [for (final st in _allTutorialSteps) if (field || !_fieldSteps.contains(st.title)) st];
  }

  /// 필드가 열려야 보이는 안내 (단계별 열기 — 필드가 열릴 때 따로 안내한다).
  static const _fieldSteps = {'나의 필드', '상점 · 가방 · 출석 · 습관', '필드와 도감'};

  List<TutorialStep> get _allTutorialSteps => [
        const TutorialStep(
          title: '모아루틴에 온 걸 환영해요!',
          body: '습관을 지키면 루틴몬이 함께 자라는 곳이에요. 루틴몬은 여기 사는 동물 친구들이에요. 화면을 하나씩 알려 드릴게요.',
        ),
        TutorialStep(
          targets: _monsterKeys,
          title: '나의 필드',
          body: '함께하는 몬스터가 여기서 지내요. 몬스터를 누르면 쓰다듬고, 간식을 주고, 같이 놀 수 있어요.',
        ),
        TutorialStep(
          targets: [_tabKeys[MainShell.todayTab]],
          title: '홈 화면',
          body: '앱을 열면 가장 먼저 보이는 곳이에요. 오늘 할 습관과 성실도, 루틴몬 한 마리의 응원이 있어요. 말풍선을 누르면 챗봇으로 가요.',
        ),
        TutorialStep(
          targets: [_tabKeys[MainShell.chatTab]],
          title: '챗봇에서 습관 체크',
          body: '하루에 한 번, 챗봇에게 오늘 습관을 알려 주세요. 성실도만큼 골드를 받고 '
              '탐색을 ${Economy.encountersPerDay}번 할 수 있어요. 탐색에서 새 몬스터를 만나요.',
        ),
        TutorialStep(
          targets: [_walletKey],
          title: '골드와 성실볼',
          body: '골드로 상점에서 물약과 성실볼을 사요. 성실볼은 탐색에서 만난 몬스터를 잡을 때 써요. '
              '골드 옆 + 를 누르면 골드 얻는 법이 나와요.',
        ),
        TutorialStep(
          targets: [_iconsKey],
          title: '상점 · 가방 · 출석 · 습관',
          body: '상점에서 물건을 사고, 가방에서 꺼내 써요. 출석부에서는 연속 출석을 보고, 습관에서는 새 습관을 추가하거나 그만둘 수 있어요.',
        ),
        TutorialStep(
          targets: [_tabKeys[MainShell.homeTab], _tabKeys[MainShell.dexTab]],
          title: '필드와 도감',
          body: '가운데 필드 탭이 지금 이 화면이에요. 도감에는 만난 루틴몬이 기록돼요.',
        ),
        const TutorialStep(
          title: '이제 시작해 볼까요?',
          body: '낯선 말이 나오면 옆의 ? 를 눌러 보세요. 이 안내는 설정(톱니바퀴)에서 언제든 다시 볼 수 있어요.',
        ),
      ];

  /// 튜토리얼 카드에 세울 안내 캐릭터: 대화 상대 몬스터 (없으면 필드 첫 몬스터).
  Widget? _tutorialGuide(GameState s) {
    final m = s.monsterByUid(s.chatPartnerUid) ?? s.fieldMonsters.firstOrNull;
    return m == null ? null : PixelImage(Catalog.speciesById(m.speciesId).assetAt(m.level), height: 44);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncMusic();
      // 홈에 들어온 것이 곧 오늘 출석 (하루 1번, 습관 체크와는 별개)
      if (mounted) runGameAction(context, (r) => r.attend());
    });
  }

  /// 본문 위쪽 가운데에 1.8초 동안 알림을 띄운다. [coin]이면 금화 아이콘을 붙인다.
  void toast(String text, {bool coin = false}) {
    _toastTimer?.cancel();
    setState(() {
      _toastText = text;
      _toastCoin = coin;
    });
    _toastTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _toastText = null);
    });
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    shopRequests.dispose();
    super.dispose();
  }

  // ---------- 단계별 열기 (D-100) ----------
  Unlocks? get _unlocks => UnlocksScope.maybeOf(context);

  /// 열린 기능인지 (저장소가 없으면 전부 열림).
  bool _isOpen(Feature f) => _unlocks?.isOpen(f) ?? true;

  static const _tabFeature = {MainShell.homeTab: Feature.field, MainShell.dexTab: Feature.dex, MainShell.statsTab: Feature.stats};
  bool _tabOpen(int i) => _tabFeature[i] == null || _isOpen(_tabFeature[i]!);

  /// 홈 아이콘 (선물함 · 가방) — 비추기 대상.
  final bagKey = GlobalKey();
  final giftKey = GlobalKey();

  bool _tabInit = false;
  final List<Feature> _celebrate = []; // 축하 창을 띄울 차례
  bool _celebrating = false;
  List<TutorialStep>? _spotlight; // 열린 자리를 비추는 안내 한 장

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_tabInit) return;
    _tabInit = true;
    // 필드가 아직 잠겨 있으면 튜토리얼도 오늘 탭에서
    if (widget.showTutorial && !_isOpen(Feature.field)) _tab = MainShell.todayTab;
  }

  /// 게임이 바뀔 때마다 (그린 뒤) 조건을 다시 보고, 새로 열린 기능을 축하한다.
  void _checkUnlocks(GameState s) {
    final u = _unlocks;
    if (u == null || !u.loaded || !u.fresh) return;
    final opened = u.evaluate(s);
    if (opened.isEmpty && _celebrate.isEmpty) return;
    _celebrate.addAll(opened);
    _nextCelebration();
  }

  Future<void> _nextCelebration() async {
    if (_celebrating || _tutorial || _spotlight != null || _celebrate.isEmpty || !mounted) return;
    _celebrating = true;
    final f = _celebrate.removeAt(0);
    final go = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '닫기',
      barrierColor: AppColors.black.withValues(alpha: 0.55),
      pageBuilder: (ctx, _, __) => _UnlockPopup(feature: f),
    );
    _celebrating = false;
    if (!mounted) return;
    if (go == true) {
      final tab = switch (f) { Feature.dex => MainShell.dexTab, Feature.stats => MainShell.statsTab, _ => MainShell.homeTab };
      goTab(tab);
      final target = switch (f) {
        Feature.bag => bagKey,
        Feature.gift => giftKey,
        Feature.field => _tabKeys[MainShell.homeTab],
        Feature.dex => _tabKeys[MainShell.dexTab],
        Feature.stats => _tabKeys[MainShell.statsTab],
      };
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _spotlight = [TutorialStep(targets: [target], title: '${f.label}${josaIGa(f.label)} 열렸어요!', body: f.description)]);
        }
      });
    } else {
      _nextCelebration();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = GameScope.of(context);
    UnlocksScope.maybeOf(context); // 열림이 바뀌면 다시 그림
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkUnlocks(s);
    });
    // PopScope: 휴대폰 뒤로가기를 가로채는 위젯. canPop이 true일 때만 앱을 나간다.
    return PopScope(
      canPop: _onBack == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack?.call();
      },
      child: Stack(
        children: [
          _scaffold(context),
          if (_tutorial)
            Positioned.fill(
              child: TutorialOverlay(steps: _tutorialSteps, guide: _tutorialGuide(s), onDone: _endTutorial),
            ),
          if (_spotlight != null)
            Positioned.fill(child: TutorialOverlay(steps: _spotlight!, onDone: _endSpotlight)),
        ],
      ),
    );
  }

  Widget _scaffold(BuildContext context) {
    // 챗봇에서 자판이 올라오면 상단 바를 숨겨 대화가 보이게 한다 (11-12).
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final focus = _focusMode.contains(_tab);
    final hideTopBar = focus || _topBarHidden.contains(_tab) || (_tab == MainShell.chatTab && keyboardOpen);
    // 홈(시안 C2, 12-02): 어두운 띠 없이 필드 장면 위에 날짜 · 골드 · 성실볼이 뜬다
    final overlayTop = !hideTopBar && _tab == MainShell.todayTab;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (!hideTopBar && !overlayTop) _TopBar(walletKey: _walletKey),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IndexedStack(
                      index: _tab,
                      children: [
                        HabitsScreen(active: _tab == MainShell.todayTab),
                        ChatScreen(active: _tab == MainShell.chatTab, keyboardOpen: keyboardOpen),
                        HomeScreen(
                          active: _tab == MainShell.homeTab,
                          tutorial: _tutorial,
                          monsterKeys: _monsterKeys,
                          iconsKey: _iconsKey,
                          bagKey: bagKey,
                          giftKey: giftKey,
                        ),
                        DexScreen(active: _tab == MainShell.dexTab),
                        StatsScreen(active: _tab == MainShell.statsTab),
                      ],
                    ),
                  ),
                  if (overlayTop)
                    Positioned(left: 0, right: 0, top: 0, child: _TopBar(walletKey: _walletKey, overlay: true)),
                  if (_toastText != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: overlayTop ? 72 : 14, // 홈은 떠 있는 칩 아래로
                      child: IgnorePointer(child: Center(child: PixelToast(text: _toastText!, coin: _toastCoin))),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: focus ? null : Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
        decoration: const BoxDecoration(
          color: AppColors.nightDeep,
          borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
          border: Border(top: BorderSide(color: AppColors.nightLine, width: 2)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              // 탭 5칸은 늘 보인다. 잠긴 칸은 흐리게 + 자물쇠, 누르면 여는 조건 (11-27, D-101)
              for (var i = 0; i < _tabs.length; i++)
                Expanded(
                  child: Semantics(
                    label: _tabOpen(i) ? null : '${_tabs[i]} 잠김',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _tabOpen(i) ? goTab(i) : toast(_tabFeature[i]!.lockHint),
                      // 잠긴 칸: 아이콘 · 글자만 60%로 흐리게, 자물쇠 배지는 또렷하게 (11-27 — 어두운 바탕에서 안 보였음)
                      child: Container(
                        key: _tabKeys[i],
                        height: 54,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: _tab == i ? AppColors.purpleDeep : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Opacity(
                                  opacity: _tabOpen(i) ? 1 : 0.6,
                                  child: PixelIcon(
                                    layers: [PixelLayer(PixelIcons.nav[_tabIcons[i]], _tab == i ? AppColors.gold : AppColors.textMuted)],
                                    size: 20,
                                  ),
                                ),
                                if (!_tabOpen(i))
                                  Positioned(
                                    right: -10,
                                    bottom: -6,
                                    child: Container(
                                      width: 16,
                                      height: 16,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: AppColors.cream,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: AppColors.purple, width: 1.5),
                                      ),
                                      child: const Icon(Icons.lock_rounded, size: 10, color: AppColors.purpleDeep),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Opacity(
                              opacity: _tabOpen(i) ? 1 : 0.6,
                              child: Text(_tabs[i],
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: _tab == i ? FontWeight.w700 : FontWeight.w400,
                                      color: _tab == i ? AppColors.gold : AppColors.textMuted)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({this.walletKey, this.overlay = false});

  /// 골드 · 성실볼 묶음 (튜토리얼이 가리킨다).
  final GlobalKey? walletKey;

  /// 홈(시안 C2): 어두운 띠 없이 필드 장면 위에 칩으로 뜬다 — 날짜는 반투명 남색 칩, 설정은 동그라미 (12-02).
  final bool overlay;

  static const _weekdays = ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'];

  String _fmt(int v) => v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

  @override
  Widget build(BuildContext context) {
    final s = GameScope.of(context);
    final now = DateTime.now();
    final date = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('DAY ${s.dayCount} · ${_weekdays[now.weekday - 1]}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                    const SizedBox(height: 2),
                    Text('${now.month}월 ${now.day}일',
                        style: const TextStyle(fontFamily: AppTheme.pixelFont, fontSize: 21, fontWeight: FontWeight.w700, shadows: [
                          Shadow(color: AppColors.ink, offset: Offset(0, 2)),
                        ])),
                  ],
                );
    return Container(
      padding: overlay ? const EdgeInsets.fromLTRB(14, 12, 12, 0) : const EdgeInsets.fromLTRB(12, 10, 12, 9),
      decoration: overlay
          ? null
          : const BoxDecoration(
              color: AppColors.nightDeep,
              border: Border(bottom: BorderSide(color: AppColors.nightLine, width: 3)),
            ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: overlay
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 6, 14, 6),
                          decoration: BoxDecoration(
                            color: AppColors.nightDeep.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: date,
                        ),
                      )
                    : date,
              ),
              Row(
                key: walletKey,
                mainAxisSize: MainAxisSize.min,
                children: [
              CoinChip(
                text: _fmt(s.gold),
                big: true,
                addLabel: '골드 얻는 법',
                onAdd: () => showInfoPopup(context, title: '골드 얻는 법', items: const [
                  ('습관 체크하기', '챗봇에서 습관을 체크하면 성실도가 쌓이고, 성실도 1점마다 ${Economy.goldPerSincerity}골드를 받아요.'),
                  ('성실도 레벨업', '카테고리 성실도 레벨이 오를 때마다 ${Economy.categoryLevelUpGold}골드를 받아요.'),
                  ('이미 있는 몬스터', '이미 가진 몬스터가 또 나오면 볼을 던지지 않고 바로 ${Economy.duplicateMonsterGold}골드를 받아요.'),
                ]),
              ),
              const SizedBox(width: 8),
              const SizedBox(width: 8),
                  BallChip(count: s.balls, onTap: () => MainShell.maybeOf(context)?.openShop()),
                ],
              ),
              const SizedBox(width: 4),
              overlay
                  ? Container(
                      decoration: BoxDecoration(color: AppColors.nightDeep.withValues(alpha: 0.78), shape: BoxShape.circle),
                      padding: const EdgeInsets.all(6),
                      child: const _SettingsButton(),
                    )
                  : const _SettingsButton(),
            ],
          ),
        ],
      ),
    );
  }
}

/// 상단 바 오른쪽 위 톱니바퀴 → 설정 창 (배경음악 · 계정 · 로그아웃 · 회원 탈퇴).
class _SettingsButton extends StatelessWidget {
  const _SettingsButton();

  void _open(BuildContext context) {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '설정 닫기',
      barrierColor: AppColors.black.withValues(alpha: 0),
      pageBuilder: (ctx, _, __) => _SettingsPopup(shellContext: context),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '설정',
      excludeSemantics: true,
      onTap: () => _open(context),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        child: const Padding(
          padding: EdgeInsets.all(4),
          child: PixelIcon(
            layers: [
              PixelLayer(PixelIcons.gear, AppColors.textMuted),
              PixelLayer(PixelIcons.gearHole, AppColors.nightDeep),
            ],
            size: 16,
          ),
        ),
      ),
    );
  }
}

class _SettingsPopup extends StatelessWidget {
  const _SettingsPopup({required this.shellContext});
  final BuildContext shellContext;

  static const _providerName = {
    AuthProvider.email: '이메일',
    AuthProvider.kakao: '카카오',
    AuthProvider.google: 'Google',
  };

  Future<void> _logout(BuildContext context) async {
    final nav = Navigator.of(context);
    final auth = AuthScope.maybeRead(context);
    nav.pop();
    await auth?.signOut();
    nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const AuthGate()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final bgm = BgmScope.of(context);
    final session = AuthScope.maybeRead(context)?.session;
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        onTap: () => Navigator.of(context).pop(),
        child: PopupCard(
          title: '설정',
          ribbonColor: AppColors.purple,
          ribbonText: AppColors.white,
          maxWidth: 290,
          children: [
            GestureDetector(
              onTap: () {}, // 카드 안을 눌러도 닫히지 않게
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('배경음악',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.brownText)),
                      ),
                      SizedBox(
                        width: 84,
                        child: PixelButton(
                          label: bgm.enabled ? '켜짐' : '꺼짐',
                          semanticLabel: bgm.enabled ? '배경음악 끄기' : '배경음악 켜기',
                          onPressed: () => bgm.setEnabled(!bgm.enabled),
                          color: bgm.enabled ? AppColors.green : AppColors.parchment,
                          shadowColor: bgm.enabled ? AppColors.fieldGreen : AppColors.parchmentShadow,
                          textColor: AppColors.brownText,
                          height: 36,
                          depth: 3,
                          fontSize: 12,
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Expanded(
                        child: Text('튜토리얼',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.brownText)),
                      ),
                      SizedBox(
                        width: 84,
                        child: PixelButton(
                          label: '다시 보기',
                          semanticLabel: '튜토리얼 다시 보기',
                          onPressed: () {
                            Navigator.of(context).pop();
                            MainShell.of(shellContext).startTutorial();
                          },
                          color: AppColors.parchment,
                          shadowColor: AppColors.parchmentShadow,
                          textColor: AppColors.brownText,
                          height: 36,
                          depth: 3,
                          fontSize: 12,
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                  if (session != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      '${_providerName[session.provider]} 계정으로 로그인됨'
                      '${session.email != null ? '\n${session.email}' : ''}',
                      style: const TextStyle(fontSize: 11, height: 1.6, color: AppColors.brownMuted),
                    ),
                    const SizedBox(height: 10),
                    PixelButton(
                      label: '로그아웃',
                      onPressed: () => _logout(context),
                      color: AppColors.redSoft,
                      shadowColor: AppColors.redShadow,
                      textColor: AppColors.white,
                      height: 42,
                      depth: 4,
                      fontSize: 12,
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: () {
                        final nav = Navigator.of(context)..pop();
                        WithdrawPopup.show(nav.context);
                      },
                      child: const Text('회원 탈퇴', style: TextStyle(fontSize: 12, color: AppColors.brownMuted)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 새 기능이 열렸을 때 축하 창: 이름 · 한 줄 설명 · [보러 가기] / [나중에] (D-100).
class _UnlockPopup extends StatelessWidget {
  const _UnlockPopup({required this.feature});
  final Feature feature;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: PopupCard(
        title: '새 기능!',
        ribbonColor: AppColors.gold,
        ribbonText: AppColors.night,
        maxWidth: 300,
        children: [
          Text('${feature.label}${josaIGa(feature.label)} 열렸어요!',
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: AppTheme.pixelFont, fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.brownText)),
          const SizedBox(height: 8),
          Text(feature.description,
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, height: 1.6, color: AppColors.brownText)),
          const SizedBox(height: 16),
          PixelButton(label: '보러 가기', onPressed: () => Navigator.of(context).pop(true)),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('나중에', style: TextStyle(fontSize: 13, color: AppColors.brownMuted)),
          ),
        ],
      ),
    );
  }
}
