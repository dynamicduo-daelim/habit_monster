import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/audio/bgm.dart';
import '../../core/constants/app_assets.dart';
import '../../core/constants/economy.dart';
import '../../core/state/game_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/help_button.dart';
import '../../core/widgets/pixel_icon.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/pixel_icons.dart';
import '../shell/game_action.dart';
import '../shell/main_shell.dart';
import 'attendance_popup.dart';
import 'bag_overlay.dart';
import 'habit_manage_screen.dart';
import 'home_parts.dart';
import '../../core/state/unlocks.dart';
import '../gift/gift_box_screen.dart';
import 'monster_overlay.dart';
import 'purchase_popups.dart';
import 'quest_sheet.dart';
import 'quest_tab.dart';
import 'shop_overlay.dart';
import 'surprise_popup.dart';
import '../../core/state/surprise_seen.dart';

enum HomeOverlayKind { none, shop, bag, monster }

/// 필드 위 몬스터 한 마리의 위치 (본문 크기 대비 %).
class _FieldPos {
  const _FieldPos(this.x, this.y, this.flip);
  final double x;
  final double y;
  final bool flip;
}

/// 홈: 초원 위를 몬스터들이 돌아다니고, 가끔 호감도에 맞는 말을 한다.
/// 오른쪽 위 상점·가방, 아래 슬라이드 시트, 몬스터를 누르면 교감 창.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.active = true,
    this.tutorial = false,
    this.monsterKeys,
    this.iconsKey,
    this.bagKey,
    this.giftKey,
  });

  /// 홈 탭이 보이는 중인지 (아니면 돌아다니기/말풍선을 멈춘다).
  final bool active;

  /// 튜토리얼이 떠 있는지 (몬스터를 멈추고 열려 있던 창을 닫는다).
  final bool tutorial;

  /// 튜토리얼이 가리킬 곳: 필드 몬스터들(필드 순서대로) · 오른쪽 위 아이콘들 · 아래 시트.
  final List<GlobalKey>? monsterKeys;
  final GlobalKey? iconsKey;

  /// 가방 · 선물함 아이콘 — 단계별 열기 때 그 자리를 비춘다 (D-100).
  final GlobalKey? bagKey;
  final GlobalKey? giftKey;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _rand = Random();
  final Map<String, _FieldPos> _pos = {};
  Map<String, String> _talk = {};
  Timer? _wander;
  Timer? _firstWander;
  Timer? _bob;
  Timer? _chatter;
  Timer? _talkClear;
  int _tick = 0;

  /// 끌고 있는 몬스터 (한 번에 한 마리).
  String? _dragUid;

  /// 옮긴 자리에서 쉬는 중인 몬스터 → 다시 돌아다니게 할 타이머.
  final Map<String, Timer> _rest = {};

  HomeOverlayKind _overlay = HomeOverlayKind.none;
  String? _selUid;
  bool _monFeedOpen = false;
  String? _monFirstLine;
  String? _shopLine;

  /// 상점(구매 팝업 포함)이 열려 있어 상점 곡을 틀었는지.
  bool _shopMusic = false;

  /// 상점 수량 팝업에 띄운 물건 / 방금 산 것 (구매 완료 팝업).
  ShopItem? _qtyItem;
  Purchase? _purchase;

  @override
  void initState() {
    super.initState();
    _firstWander = Timer(const Duration(milliseconds: 400), _step);
    _wander = Timer.periodic(const Duration(milliseconds: 2600), (_) => _step());
    _bob = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() => _tick++);
    });
    _chatter = Timer.periodic(const Duration(milliseconds: 5200), (_) => _chatterStep());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openingChatter();
      _shopRequests = MainShell.maybeOf(context)?.shopRequests?..addListener(_openShop);
      _checkSurprise();
    });
  }

  // ---------- 깜짝 퀘스트 알림 (기획 2026-12-03-퀘스트-화면) ----------
  /// `!`를 띄운 몬스터 (없으면 null).
  String? _alertUid;
  bool _surpriseBusy = false;

  /// 가방을 처음 열 탭 (0 아이템, 1 몬스터).
  int _bagTab = 0;

  /// 필드 아래 퀘스트 바텀시트 (가기 ▶ · 창을 닫을 때 접는다).
  final _questSheet = GlobalKey<QuestSheetState>();

  /// 퀘스트를 조회해 새 깜짝이 있으면: 몬스터 옆 `!` → 한 줄 알림 → 팝업. 같은 날 같은 퀘스트는 한 번만 (기기에 기억).
  /// 서버가 푸시를 주지 않아서, 홈이 보일 때마다 조회로 알아챈다.
  Future<void> _checkSurprise() async {
    if (_surpriseBusy || !mounted || !widget.active || widget.tutorial) return;
    _surpriseBusy = true;
    try {
      final s = GameScope.read(context);
      await runGameAction(context, (r) => r.loadQuests(), onError: (_) {});
      final q = s.surprise;
      if (!mounted || q == null || q.done) return;
      if (await SurpriseSeen.isSeen(q.code)) {
        s.markSurpriseSeen();
        return;
      }
      final target = s.fieldMonsters.where((m) => m.uid == q.targetMonsterId).firstOrNull ?? s.fieldMonsters.firstOrNull;
      if (!mounted || !_idle || target == null) return; // 다른 창이 떠 있으면 다음에
      _talkClear?.cancel();
      setState(() {
        _alertUid = target.uid;
        _talk = {}; // 말풍선이 ! 를 가리지 않게
      });
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;
      MainShell.of(context).toast('깜짝 퀘스트가 나타났어요!');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!mounted || !_idle) return; // 그사이 다른 탭 · 창으로 갔으면 팝업을 띄우지 않고 다음에 다시
      await SurpriseSeen.markSeen(q.code);
      s.markSurpriseSeen();
      if (!mounted) return;
      final tm = s.monsterByUid(q.targetMonsterId);
      final go = await showSurprisePopup(
        context,
        q,
        monsterAsset: tm == null ? null : Catalog.speciesById(tm.speciesId).assetAt(tm.level),
      );
      if (!mounted) return;
      setState(() => _alertUid = null);
      if (go) _goQuest(q);
    } finally {
      _surpriseBusy = false;
      if (mounted && _alertUid != null) setState(() => _alertUid = null);
    }
  }

  /// 퀘스트 "가기 ▶": 열려 있던 창을 닫고 퀘스트에 맞는 곳으로.
  void _goQuest(Quest q) {
    final shell = MainShell.of(context);
    final s = GameScope.read(context);
    final go = questGoOf(q);
    final u = UnlocksScope.maybeOf(context);
    // 아직 잠긴 곳으로는 보내지 않는다 (단계별 열기, D-100)
    final need = switch (go) {
      QuestGo.bagItems || QuestGo.bagMonsters => Feature.bag,
      QuestGo.dex => Feature.dex,
      _ => null,
    };
    if (need != null && u != null && !u.isOpen(need)) {
      _close();
      shell.toast(need.lockHint);
      return;
    }
    switch (go) {
      case QuestGo.field:
        _close();
        final m = s.monsterByUid(q.targetMonsterId);
        if (m != null) _openMonster(m);
      case QuestGo.feed:
        final m = s.monsterByUid(q.targetMonsterId);
        if (m != null) {
          _openMonster(m, feed: true);
        } else {
          _close();
        }
      case QuestGo.partner:
        _close();
        final m = s.fieldMonsters.where((m) => m.uid != s.chatPartnerUid).firstOrNull;
        if (m != null) _openMonster(m);
      case QuestGo.bagItems:
        setState(() {
          _bagTab = 0;
          _overlay = HomeOverlayKind.bag;
        });
      case QuestGo.bagMonsters:
        setState(() {
          _bagTab = 1;
          _overlay = HomeOverlayKind.bag;
        });
      case QuestGo.shop:
        _openShop();
      case QuestGo.explore:
        _close();
        shell.goTab(MainShell.chatTab);
      case QuestGo.dex:
        _close();
        shell.goTab(MainShell.dexTab);
      case QuestGo.habits:
        _close();
        shell.goTab(MainShell.habitsTab);
      case QuestGo.timer:
        _close();
        shell.openTimer();
    }
  }

  /// 상단 바 성실볼 칩 → 상점 (셸이 보내는 요청).
  ValueNotifier<int>? _shopRequests;

  bool get _idle => widget.active && !widget.tutorial && _overlay == HomeOverlayKind.none;

  @override
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) WidgetsBinding.instance.addPostFrameCallback((_) => _checkSurprise()); // 그리는 중에 상태를 바꾸지 않게
    if (widget.tutorial && !old.tutorial) {
      _iconsHidden = false; // 튜토리얼이 아이콘을 가리킨다
      _overlay = HomeOverlayKind.none;
      _qtyItem = null;
      _purchase = null;
      _talk = {};
    }
  }

  String _randomLine(OwnedMonster m) {
    final lines = Catalog.speciesById(m.speciesId).lines[tierOf(m.affection)]!;
    return lines[_rand.nextInt(lines.length)];
  }

  // ---------- 필드 ----------
  /// 마지막으로 그린 필드 크기 (걷기 타이머가 영역을 계산할 때 쓴다).
  BoxConstraints? _fieldBox;

  // ---------- 오른쪽 아이콘 줄 (숨기기) ----------
  static const _iconRight = 14.0, _iconTop = 14.0, _iconColumnW = 64.0;
  /// 필드 카드와 화면 가장자리 사이 (둥근 필드 카드, D-54).
  static const _fieldInset = 8.0;
  static const _handleW = 22.0, _handleH = 56.0;

  /// 아이콘 줄을 오른쪽으로 밀어 숨겼는지.
  bool _iconsHidden = false;

  /// 오른쪽 아이콘이 위아래로 흔들리는 높이.
  static const double _iconBob = 2;
  double _iconSwipe = 0;

  /// 아이콘 줄의 높이를 재는 키 (튜토리얼이 키를 주면 그것을 쓴다).
  final _ownIconsKey = GlobalKey();
  GlobalKey get _iconsKey => widget.iconsKey ?? _ownIconsKey;

  void _setIconsHidden(bool hidden) {
    if (_iconsHidden != hidden) setState(() => _iconsHidden = hidden);
  }

  /// 몬스터가 가리면 안 되는 오른쪽 위 버튼 영역 (필드 안 px). 숨겼으면 손잡이만.
  Rect _buttonsRect(double w) {
    if (_iconsHidden) return Rect.fromLTWH(w - _handleW - 6, _iconTop + 40 - 6, _handleW + 6, _handleH + 12);
    final colH = _iconsKey.currentContext?.size?.height ?? 300;
    const gap = 6.0;
    return Rect.fromLTWH(w - _iconRight - _iconColumnW - gap, 0, _iconColumnW + _iconRight + gap, _iconTop + colH + gap);
  }

  _FieldPos _initialPos(int i) => _FieldPos(4.0 + i * 16, 52.0 + (i % 2) * 10, false);

  /// 몬스터가 다닐 수 있는 영역 = 잔디 전체 (본문 크기 대비 %, 몬스터 왼쪽 위 기준). 걷기와 끌기가 같은 규칙을 쓴다.
  /// 위: 발(그림 아래 끝)이 숲 바로 아래 잔디에 닿는 곳, 그리고 "나의 필드" 바 아래. 아래: 이름표가 접힌 시트 위에 보이는 곳.
  /// 오른쪽 위 아이콘 줄([_buttonsRect])은 가리지 않는다 — 그 아래쪽 잔디는 다닐 수 있다.
  /// 화면 크기마다 배경이 다르게 잘려서 px로 계산한다. [x] · [y]를 이 영역 안의 가장 가까운 곳으로 옮겨 돌려준다.
  (double, double) _place(BoxConstraints box, MonsterSpecies sp, double x, double y) {
    final w = box.maxWidth, h = box.maxHeight;
    final scale = max(w / AppAssets.homeFieldW, h / AppAssets.homeFieldH); // BoxFit.cover
    final imgH = AppAssets.homeFieldH * scale;
    final grassPx = h - imgH + imgH * AppAssets.homeFieldGrassTop; // 아래 맞춤 (bottomCenter)
    const labelH = 24.0; // 그림자 + 이름표
    const columnW = 100.0; // 그림 · 이름표가 차지하는 폭 (대략)
    const leftGap = 20.0, rightGap = 6.0; // 왼쪽은 말풍선이 덜 잘리게 조금 더
    const fieldBarBottom = 12.0 + 28 + 6; // "나의 필드" 바 위치(top 12) + 높이 + 틈
    const monH = MonsterSpecies.fieldBox + labelH;
    final minX = leftGap, maxX = max(minX, w - columnW - rightGap);
    final minY = max(fieldBarBottom, grassPx - MonsterSpecies.fieldBox + 6);
    final maxY = max(minY, h - QuestSheet.closedHeight - 8 - monH); // 접힌 퀘스트 시트 위에서만 (12-07)
    var px = (x / 100 * w).clamp(minX, maxX), py = (y / 100 * h).clamp(minY, maxY);

    // 버튼 영역과 겹치면 왼쪽으로 비키거나 아래로 내려가기 중 덜 움직이는 쪽
    final b = _buttonsRect(w);
    if (Rect.fromLTWH(px, py, columnW, monH).overlaps(b)) {
      final toLeft = b.left - columnW; // 오른쪽 끝이 버튼 왼쪽에 닿게
      final toDown = b.bottom; // 위 끝이 버튼 아래에 닿게
      final canLeft = toLeft >= minX, canDown = toDown <= maxY;
      if (canLeft && (!canDown || px - toLeft <= toDown - py)) {
        px = toLeft;
      } else if (canDown) {
        py = toDown;
      }
    }
    return (px / w * 100, py / h * 100);
  }

  void _step() {
    final box = _fieldBox;
    if (!mounted || !_idle || box == null) return;
    final mons = GameScope.read(context).fieldMonsters;
    setState(() {
      for (var i = 0; i < mons.length; i++) {
        final m = mons[i];
        if (m.uid == _dragUid || _rest.containsKey(m.uid)) continue; // 끄는 중 · 옮긴 자리에서 쉬는 중
        final c = _pos[m.uid] ?? _initialPos(i);
        final sp = Catalog.speciesById(m.speciesId);
        final (nx, ny) = _place(box, sp, c.x + (_rand.nextDouble() * 34 - 17), c.y + (_rand.nextDouble() * 14 - 7));
        _pos[m.uid] = _FieldPos(nx, ny, sp.facesLeft && nx > c.x);
      }
    });
  }

  // ---------- 끌어 옮기기 ----------
  void _dragStart(OwnedMonster m, int i) {
    if (!_idle || _dragUid != null) return;
    _rest.remove(m.uid)?.cancel();
    setState(() {
      _dragUid = m.uid;
      _pos[m.uid] ??= _initialPos(i);
      _talk = Map.of(_talk)..remove(m.uid);
    });
  }

  void _dragMove(OwnedMonster m, DragUpdateDetails d, BoxConstraints box) {
    if (_dragUid != m.uid) return;
    final c = _pos[m.uid]!;
    final sp = Catalog.speciesById(m.speciesId);
    final (nx, ny) = _place(box, sp, c.x + d.delta.dx / box.maxWidth * 100, c.y + d.delta.dy / box.maxHeight * 100);
    final flip = d.delta.dx == 0 ? c.flip : sp.facesLeft && d.delta.dx > 0;
    setState(() => _pos[m.uid] = _FieldPos(nx, ny, flip));
  }

  /// 내려놓은 몬스터의 한마디 (호감도 단계별).
  static const _dropLines = {
    AffectionTier.low: ['…내려 줘.', '어디로 데려가는 거야?', '(두리번두리번)'],
    AffectionTier.mid: ['여기도 괜찮네!', '우와, 높다!', '새 자리 좋아!'],
    AffectionTier.high: ['한 번 더! 한 번 더!', '네가 옮겨 주니까 좋아!', '여기서 기다릴게!'],
  };

  /// 하트가 뿅뿅 튀어나오는 몬스터 → 몇 번째 하트인지 (애니메이션을 새로 시작하는 키).
  final Map<String, int> _hearts = {};
  final Map<String, Timer> _heartClear = {};

  /// 내려놓기: 한마디 하고, 그 자리에서 잠깐 쉬다가 다시 돌아다닌다.
  /// 오늘 처음이면 호감도 +1과 함께 하트가 뿅뿅 (단계가 오르면 토스트도).
  Future<void> _dragEnd(OwnedMonster m) async {
    if (_dragUid != m.uid) return;
    setState(() => _dragUid = null);
    _rest[m.uid] = Timer(Economy.dragRest, () => _rest.remove(m.uid));
    final before = tierOf(m.affection);
    final gain = await runGameAction(context, (r) => r.dragMonster(m)) ?? 0;
    if (!mounted) return;
    final after = tierOf(m.affection);
    final lines = _dropLines[after]!;
    _showTalk({m.uid: lines[_rand.nextInt(lines.length)]}, const Duration(milliseconds: 2400));
    if (gain == 0) return;
    _heartClear.remove(m.uid)?.cancel();
    setState(() => _hearts[m.uid] = (_hearts[m.uid] ?? 0) + 1);
    _heartClear[m.uid] = Timer(const Duration(milliseconds: 1200), () {
      _heartClear.remove(m.uid);
      if (mounted) setState(() => _hearts.remove(m.uid));
    });
    if (after != before) {
      MainShell.of(context).toast('${withWa(Catalog.speciesById(m.speciesId).name)} ${tierName(after)} 사이가 됐어요!');
    }
  }

  // ---------- 말풍선 ----------
  void _showTalk(Map<String, String> talk, Duration hold) {
    _talkClear?.cancel();
    setState(() => _talk = talk);
    _talkClear = Timer(hold, () {
      if (mounted) setState(() => _talk = {});
    });
  }

  /// 처음 들어왔을 때 두 마리가 인사한다.
  void _openingChatter() {
    if (!mounted || widget.tutorial) return;
    final f = GameScope.read(context).fieldMonsters;
    if (f.length < 2) return;
    _showTalk({f[1].uid: _randomLine(f[1]), f.last.uid: _randomLine(f.last)}, const Duration(milliseconds: 3600));
  }

  void _chatterStep() {
    if (!mounted || !_idle || _alertUid != null) return;
    final f = GameScope.read(context).fieldMonsters;
    if (f.isEmpty || _rand.nextDouble() < 0.25) {
      setState(() => _talk = {});
      return;
    }
    final n = f.length > 2 && _rand.nextDouble() < 0.3 ? 2 : 1;
    final picks = f.where((m) => m.uid != _dragUid).toList()..shuffle(_rand); // 끄는 중엔 말하지 않는다
    _showTalk({for (final m in picks.take(n)) m.uid: _randomLine(m)}, const Duration(milliseconds: 3400));
  }

  // ---------- 창 열기 ----------
  @visibleForTesting
  void debugOpenMonster(OwnedMonster m) => _openMonster(m);

  void _openMonster(OwnedMonster m, {bool feed = false, String? line}) {
    setState(() {
      _overlay = HomeOverlayKind.monster;
      _selUid = m.uid;
      _monFeedOpen = feed;
      _monFirstLine = line ?? _randomLine(m);
      _talk = {};
    });
  }

  /// 교감 창에서 상점으로 넘어갔으면 그 몬스터 — 사고 나서 "몬스터에게 주기"가 여기로 돌아온다.
  String? _shopFromUid;

  void _openShop() => setState(() {
        if (_overlay == HomeOverlayKind.monster) {
          _shopFromUid = _selUid;
        } else if (_overlay != HomeOverlayKind.shop) {
          _shopFromUid = null;
        }
        _overlay = HomeOverlayKind.shop;
        _shopLine = null;
      });

  void _close() => setState(() => _overlay = HomeOverlayKind.none);

  /// 간식을 줄 몬스터: 필드의 대화 상대 → 필드 첫 몬스터 → 아무나 (없으면 null).
  OwnedMonster? _feedTarget(GameState s) {
    final field = s.fieldMonsters;
    return field.where((m) => m.uid == s.chatPartnerUid).firstOrNull ??
        field.firstOrNull ??
        s.monsters.firstOrNull;
  }

  /// [_feedTarget]에게 간식 창을 열어준다.
  void _openFeed(String line) {
    final target = _feedTarget(GameScope.read(context));
    if (target == null) {
      _close();
      MainShell.of(context).toast('아직 함께하는 몬스터가 없어요');
      return;
    }
    _openMonster(target, feed: true, line: line);
  }

  /// 가방에서 "사용하러 가기".
  void _useFromBag(String key) {
    final shell = MainShell.of(context);
    if (key == Catalog.seongsilBall.id) {
      _close();
      shell.goTab(MainShell.chatTab);
      shell.toast('탐색할 때 성실볼을 쓸 수 있어요');
      return;
    }
    _openFeed('그거 나 주는 거야?');
  }

  // ---------- 상점 구매 ----------
  Future<void> _buy(ShopItem item, int count) async {
    final s = GameScope.read(context);
    final ok = await runGameAction(context, (r) => r.buy(item, count: count));
    if (ok != true || !mounted) return;
    setState(() {
      _qtyItem = null;
      _shopLine = ShopOverlay.reactionFor(item.id);
      _purchase = Purchase(item, count, s.ownedCount(item));
    });
  }

  /// 구매 완료 팝업의 "몬스터에게 주기" / "탐색하러 가기".
  void _usePurchase() {
    final p = _purchase!;
    setState(() => _purchase = null);
    if (p.isBall) {
      _close();
      MainShell.of(context).goTab(MainShell.chatTab);
      return;
    }
    final from = GameScope.read(context).monsterByUid(_shopFromUid);
    if (from != null) {
      _openMonster(from, feed: true, line: '방금 산 거 나 주는 거야?');
      return;
    }
    _openFeed('방금 산 거 나 주는 거야?');
  }

  @override
  void dispose() {
    for (final t in [_wander, _firstWander, _bob, _chatter, _talkClear, ..._heartClear.values, ..._rest.values]) {
      t?.cancel();
    }
    _shopRequests?.removeListener(_openShop);
    super.dispose();
  }

  /// 상점이 열리면 상점 곡, 닫히면 홈 곡으로 (그리기가 끝난 뒤 셸에 알린다).
  void _syncShopMusic() {
    final open = _overlay == HomeOverlayKind.shop || _qtyItem != null || _purchase != null;
    if (open == _shopMusic) return;
    _shopMusic = open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) MainShell.maybeOf(context)?.setMusicOverride(MainShell.homeTab, open ? BgmTrack.shop : null);
    });
  }

  /// 교감 창이 열려 있으면 셸의 상단 바를 숨긴다 (창이 화면 위 끝까지, 11-12).
  bool _topBarHidden = false;
  void _syncTopBar(bool hide) {
    if (hide == _topBarHidden) return;
    _topBarHidden = hide;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) MainShell.maybeOf(context)?.setTopBarHidden(MainShell.homeTab, hide);
    });
  }

  /// 뒤로가기로 닫을 맨 위 창 하나 (#47). 닫을 게 없으면 null.
  VoidCallback? get _topLayer {
    if (_purchase != null) return () => setState(() => _purchase = null);
    if (_qtyItem != null) return () => setState(() => _qtyItem = null);
    final overlay = _overlay == HomeOverlayKind.monster
        ? GameScope.read(context).monsterByUid(_selUid) != null
        : _overlay != HomeOverlayKind.none;
    if (overlay) return _close;
    final sheet = _questSheet.currentState;
    return sheet != null && sheet.isOpen ? sheet.close : null;
  }

  void _back() => _topLayer?.call();

  /// 닫을 창이 있는지 셸에 알린다 (그리기가 끝난 뒤).
  bool _hasLayer = false;
  void _syncBack() {
    final has = _topLayer != null;
    if (has == _hasLayer) return;
    _hasLayer = has;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) MainShell.maybeOf(context)?.setBackHandler(MainShell.homeTab, has ? _back : null);
    });
  }

  @override
  Widget build(BuildContext context) {
    _syncShopMusic();
    _syncBack();
    final s = GameScope.of(context);
    final unlocks = UnlocksScope.maybeOf(context); // 단계별 열기 (D-100)
    final mons = s.fieldMonsters;
    final sel = s.monsterByUid(_selUid);
    _syncTopBar(_overlay == HomeOverlayKind.monster && sel != null);
    final bobUp = _tick.isOdd;
    // 오른쪽 아이콘은 몬스터보다 느리고 얕게 흔든다 (1초마다 2px — 4px · 0.5초는 거슬림, 11-12)
    final iconUp = (_tick ~/ 2).isOdd;

    // 아래쪽(앞)에 있는 몬스터를 나중에 그린다. 끌고 있는 몬스터는 맨 위.
    // 끌고 있는 몬스터가 맨 위, 그다음이 `!`가 뜬 몬스터
    int depth(int i) => mons[i].uid == _dragUid ? 1000 : (mons[i].uid == _alertUid ? 500 : 0);
    final order = [for (var i = 0; i < mons.length; i++) i]
      ..sort((a, b) {
        final d = depth(a).compareTo(depth(b));
        if (d != 0) return d;
        return (_pos[mons[a].uid] ?? _initialPos(a)).y.compareTo((_pos[mons[b].uid] ?? _initialPos(b)).y);
      });

    return LayoutBuilder(builder: (context, box) {
      _fieldBox = box;
      return ClipRect(
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: AppColors.night)),
            // 필드 그림은 둥근 카드 안에 (2026-10-29 시안, D-54)
            Positioned.fill(
              left: _fieldInset,
              right: _fieldInset,
              top: _fieldInset,
              bottom: _fieldInset,
              child: Container(
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.nightLine, width: 2),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: const Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: AppColors.fieldSky),
                      PixelImage(AppAssets.homeField, fit: BoxFit.cover, alignment: Alignment.bottomCenter),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 18,
              top: 18,
              child: Container(
                padding: const EdgeInsets.fromLTRB(7, 0, 3, 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: AppColors.nightDeep.withValues(alpha: 0.8),
                  border: Border.all(color: AppColors.nightLine2, width: 2),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('나의 필드 ${mons.length}/${Economy.fieldCapacity}',
                        style: const TextStyle(fontSize: 10, color: AppColors.purpleSoft)),
                    const SizedBox(width: 2),
                    const HelpButton(title: '나의 필드', items: [
                      ('필드가 뭐예요?', '함께 지내는 몬스터가 돌아다니는 곳이에요. 최대 ${Economy.fieldCapacity}마리까지 꺼내 둘 수 있어요.'),
                      ('몬스터와 놀기', '몬스터를 누르면 쓰다듬기 · 간식 주기 · 놀아주기 · 말 걸기를 할 수 있어요. 친해질수록 호감도(♥)가 올라요.'),
                      ('옮기기', '몬스터를 누른 채 끌면 원하는 자리로 옮길 수 있어요. 몬스터마다 하루 1번 호감도 ♥+${Economy.dragAffectionGain}.'),
                      ('넣고 꺼내기', '가방을 열면 몬스터를 필드로 꺼내거나 가방에 넣을 수 있어요.'),
                    ]),
                  ],
                ),
              ),
            ),
            for (final i in order) _monster(mons[i], i, box, bobUp),
            // 오른쪽 아이콘 줄: 오른쪽으로 밀면 화면 밖으로 숨고, 손잡이(◀)를 누르거나 왼쪽으로 밀면 다시 나온다.
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              right: _iconsHidden ? -_iconColumnW : _iconRight,
              top: _iconTop,
              child: GestureDetector(
                onHorizontalDragStart: (_) => _iconSwipe = 0,
                onHorizontalDragUpdate: (d) => _iconSwipe += d.delta.dx,
                onHorizontalDragEnd: (d) {
                  if (_iconSwipe > 24 || d.primaryVelocity! > 300) _setIconsHidden(true);
                },
                child: Column(
                key: _iconsKey,
                children: [
                  _IconSpot(
                    label: '상점',
                    semantic: '상점',
                    icon: PixelIcons.shopStall,
                    labelColor: AppColors.goldLight,
                    bob: iconUp ? -_iconBob : 0,
                    onTap: _openShop,
                  ),
                  const SizedBox(height: 6),
                  if (unlocks?.isOpen(Feature.bag) ?? true)
                  _IconSpot(
                    key: widget.bagKey,
                    label: '가방',
                    semantic: '내 가방',
                    icon: PixelIcons.fieldBag,
                    labelColor: AppColors.text,
                    bob: iconUp ? 0 : -_iconBob,
                    onTap: () => setState(() {
                      _bagTab = 0;
                      _overlay = HomeOverlayKind.bag;
                    }),
                  ),
                  if (unlocks?.isOpen(Feature.gift) ?? true) ...[
                  const SizedBox(height: 6),
                  _IconSpot(
                    key: widget.giftKey,
                    label: '선물함',
                    semantic: s.hasPendingGift ? '선물함, 받을 선물 있음' : '선물함',
                    icon: PixelIcons.fieldGift,
                    labelColor: AppColors.text,
                    bob: iconUp ? -_iconBob : 0,
                    badge: s.hasPendingGift, // 점만 — 개수는 할 일처럼 보이지 않게 (명세 v10 · D-89)
                    onTap: () => GiftBoxScreen.open(context),
                  ),
                  ],
                  const SizedBox(height: 6),
                  _IconSpot(
                    label: '출석',
                    semantic: '출석부',
                    icon: PixelIcons.fieldCalendar,
                    labelColor: AppColors.text,
                    bob: iconUp ? -_iconBob : 0,
                    onTap: () => showAttendancePopup(
                      context,
                      onGoChat: () => MainShell.of(context).goTab(MainShell.chatTab),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _IconSpot(
                    label: '습관',
                    semantic: '습관 관리',
                    icon: PixelIcons.fieldQuest,
                    labelColor: AppColors.text,
                    bob: iconUp ? 0 : -_iconBob,
                    onTap: () async {
                      // 자리가 남았으면 바로 새 습관 화면 (기획 2026-11-26-습관-빠른-추가). 등록하면 습관 탭에서 확인
                      final shell = MainShell.of(context);
                      final msg = await HabitManageScreen.open(context);
                      if (msg == null) return;
                      shell.goTab(MainShell.habitsTab);
                      shell.toast(msg);
                    },
                  ),
                ],
              ),
              ),
            ),
            // 숨겼을 때 오른쪽 끝에 남는 손잡이
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              right: _iconsHidden ? 0 : -_handleW,
              top: _iconTop + 40,
              child: Semantics(
                button: true,
                label: '아이콘 보이기',
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => _setIconsHidden(false),
                  onHorizontalDragEnd: (d) {
                    if (d.primaryVelocity! < 0) _setIconsHidden(false);
                  },
                  child: Container(
                    width: _handleW,
                    height: _handleH,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.nightDeep.withValues(alpha: 0.85),
                      border: Border.all(color: AppColors.nightLine2, width: 2),
                    ),
                    child: const Text('◀', style: TextStyle(fontSize: 11, color: AppColors.text)),
                  ),
                ),
              ),
            ),
            // 퀘스트 바텀시트 (12-07): 가방 퀘스트 탭 대신 필드 아래에
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: QuestSheet(
                key: _questSheet,
                openHeight: box.maxHeight * 0.66,
                onGo: _goQuest,
                onOpenChanged: () => setState(() {}),
              ),
            ),
            if (_overlay == HomeOverlayKind.shop)
              Positioned.fill(
                child: ShopOverlay(
                  line: _shopLine,
                  bobUp: bobUp,
                  onBuyPressed: (it) => setState(() => _qtyItem = it),
                  onClose: _close,
                ),
              ),
            if (_overlay == HomeOverlayKind.bag)
              Positioned.fill(
                child: BagOverlay(
                  key: ValueKey('bag$_bagTab'),
                  initialTab: _bagTab,
                  onClose: _close,
                  onUse: _useFromBag,
                  onShop: _openShop,
                  onMonstersChanged: () => setState(() {}),
                ),
              ),
            if (_overlay == HomeOverlayKind.monster && sel != null)
              Positioned.fill(
                child: MonsterOverlay(
                  key: ValueKey(sel.uid),
                  monster: sel,
                  initialLine: _monFirstLine ?? '',
                  initialFeedOpen: _monFeedOpen,
                  bobUp: bobUp,
                  onClose: _close,
                  onOpenShop: _openShop,
                ),
              ),
            if (_qtyItem != null)
              Positioned.fill(
                child: QuantityPopup(
                  key: ValueKey(_qtyItem!.id),
                  item: _qtyItem!,
                  onCancel: () => setState(() => _qtyItem = null),
                  onBuy: (n) => _buy(_qtyItem!, n),
                ),
              ),
            if (_purchase != null)
              Positioned.fill(
                child: PurchaseDonePopup(
                  purchase: _purchase!,
                  bobUp: bobUp,
                  onUse: _usePurchase,
                  onClose: () => setState(() => _purchase = null),
                ),
              ),
          ],
        ),
      );
    });
  }

  Widget _monster(OwnedMonster m, int i, BoxConstraints box, bool bobUp) {
    final sp = Catalog.speciesById(m.speciesId);
    final p = _pos[m.uid] ?? _initialPos(i);
    final dragging = _dragUid == m.uid;
    // 끄는 중엔 통통 대신 살짝 들려 있다 (그림자는 발밑에 남는다).
    final bob = dragging ? -10.0 : (((bobUp ? 1 : 0) + i).isOdd ? -3.0 : 0.0);
    final talk = _talk[m.uid];
    final tier = tierOf(m.affection);
    return AnimatedPositioned(
      key: ValueKey(m.uid),
      // 끄는 중엔 손가락을 바로 따라오고, 걸을 때는 천천히 움직인다.
      duration: dragging ? Duration.zero : const Duration(milliseconds: 2400),
      curve: Curves.linear,
      left: p.x / 100 * box.maxWidth,
      top: p.y / 100 * box.maxHeight,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Column(
            key: widget.monsterKeys?.elementAtOrNull(i),
            children: [
              Semantics(
                button: true,
                label: '${sp.name} 정보 보기',
                child: GestureDetector(
                  onTap: () => _openMonster(m),
                  // 누른 채 움직이면 끌어 옮기기 (짧게 누르면 위의 onTap)
                  onPanStart: (_) => _dragStart(m, i),
                  onPanUpdate: (d) => _dragMove(m, d, box),
                  onPanEnd: (_) => _dragEnd(m),
                  onPanCancel: () => _dragEnd(m),
                  child: Column(
                    children: [
                      Transform.translate(
                        offset: Offset(0, bob),
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.diagonal3Values(p.flip ? -1 : 1, 1, 1),
                          // 칸은 모두 같고, 그림은 보이는 넓이가 같게 (D-61) — 발은 칸 바닥
                          child: SizedBox(
                            width: MonsterSpecies.fieldBox,
                            height: MonsterSpecies.fieldBox,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: PixelImage(sp.assetAt(m.level),
                                  width: sp.fieldSizeAt(m.level).width, height: sp.fieldSizeAt(m.level).height),
                            ),
                          ),
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(0, -3),
                        child: Container(width: 46, height: 6, color: AppColors.ink.withValues(alpha: 0.45)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 1),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  color: AppColors.nightDeep.withValues(alpha: 0.85),
                  border: Border.all(color: AppColors.nightLine2, width: 2),
                ),
                child: Text('${sp.name} Lv.${m.level}', style: const TextStyle(fontSize: 9, color: AppColors.text)),
              ),
            ],
          ),
          if (talk != null)
            // 몬스터 머리 위 10px
            Positioned(
              top: -10,
              child: IgnorePointer(
                child: FractionalTranslation(
                  translation: const Offset(0, -1),
                  child: _TalkBubble(text: talk, tier: tier),
                ),
              ),
            ),
          if (_alertUid == m.uid)
            // 깜짝 퀘스트: 몬스터 머리 옆에 빨간 느낌표
            Positioned(top: bobUp ? -10 : -5, right: 4, child: const IgnorePointer(child: _SurpriseMark())), // 통통
          if (_hearts[m.uid] case final n?)
            // 머리 근처에서 하트 세 개가 뿅뿅 올라가며 사라진다
            Positioned(
              top: 6,
              child: IgnorePointer(child: _HeartBurst(key: ValueKey('hearts_${m.uid}_$n'))),
            ),
        ],
      ),
    );
  }
}

/// 깜짝 퀘스트가 나타났을 때 몬스터 옆에 뜨는 `!` (빨강은 앱에서 이 표시에만 쓴다).
class _SurpriseMark extends StatelessWidget {
  const _SurpriseMark();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '깜짝 퀘스트',
      child: Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.red,
          border: Border.all(color: AppColors.ink, width: 2),
          boxShadow: const [BoxShadow(color: AppColors.ink, offset: Offset(0, 3))],
        ),
        child: const Text('!',
            style: TextStyle(fontFamily: AppTheme.pixelFont, fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.white, height: 1)),
      ),
    );
  }
}

/// 호감도가 오를 때 하트 세 개가 엇갈려 튀어 오르며 사라진다 (약 1초).
class _HeartBurst extends StatelessWidget {
  const _HeartBurst({super.key});

  static const _spots = [(-22.0, 0.0), (0.0, 0.15), (22.0, 0.3)]; // (가로 위치, 늦게 시작하는 정도)

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1000),
      builder: (context, t, _) => SizedBox(
        width: 70,
        height: 20,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            for (final (dx, delay) in _spots)
              Builder(builder: (_) {
                final k = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
                return Transform.translate(
                  offset: Offset(dx, -34 * Curves.easeOut.transform(k)),
                  child: Opacity(
                    opacity: k == 0 ? 0 : (1 - k * k),
                    child: const PixelIcon(layers: [PixelLayer(PixelIcons.heart, AppColors.tierHigh)], size: 14),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

/// 필드 몬스터 말풍선: 호감도 단계 + 대사.
class _TalkBubble extends StatelessWidget {
  const _TalkBubble({required this.text, required this.tier});
  final String text;
  final AffectionTier tier;

  static Color tierColor(AffectionTier t) =>
      const {AffectionTier.low: AppColors.tierLow, AffectionTier.mid: AppColors.tierMid, AffectionTier.high: AppColors.tierHigh}[t]!;

  static Color _tierText(AffectionTier t) => const {
        AffectionTier.low: AppColors.tierLow,
        AffectionTier.mid: AppColors.tierMidText,
        AffectionTier.high: AppColors.tierHighText,
      }[t]!;

  @override
  Widget build(BuildContext context) {
    final c = tierColor(tier);
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.bottomCenter,
      children: [
        Container(
          constraints: const BoxConstraints(maxWidth: 150),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.cream,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(10),
              topRight: Radius.circular(10),
              bottomRight: Radius.circular(10),
              bottomLeft: Radius.circular(2),
            ),
            border: Border.all(color: AppColors.ink, width: 2),
            boxShadow: const [BoxShadow(color: AppColors.ink, offset: Offset(0, 3))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PixelIcon(layers: [PixelLayer(PixelIcons.heart, c)], size: 9),
                  const SizedBox(width: 4),
                  // 작은 글자에 검은 테두리를 두르면 획이 뭉개진다 → 테두리 없이, 밝은 바탕에서 읽히는 진한 색
                  Text(tierName(tier),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _tierText(tier))),
                ],
              ),
              const SizedBox(height: 2),
              Text(text, style: const TextStyle(fontSize: 10.5, height: 1.6, color: AppColors.night)),
            ],
          ),
        ),
        const Positioned(bottom: -6, child: BubbleTail(color: AppColors.cream, borderColor: AppColors.ink)),
      ],
    );
  }
}

class _IconSpot extends StatelessWidget {
  const _IconSpot({
    super.key,
    required this.label,
    required this.semantic,
    required this.icon,
    required this.labelColor,
    required this.bob,
    required this.onTap,
    this.badge = false,
  });
  final String label;
  final String semantic;
  final List<PixelLayer> icon;
  final Color labelColor;
  final double bob;
  final VoidCallback onTap;
  final bool badge;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantic,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 64,
          child: Column(
            children: [
              Transform.translate(
                offset: Offset(0, bob),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    PixelIcon(layers: icon, size: 48, outline: 3),
                    if (badge)
                      Positioned(
                        right: -4,
                        top: -4,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: AppColors.notifyDot,
                            border: Border.all(color: AppColors.ink, width: 2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 1),
              // 이름표는 본문 글꼴(Pretendard) — 테두리가 2px면 픽셀 글꼴처럼 뭉개 보여서 1px로 (11-16 사용자)
              Text(label,
                  style: TextStyle(
                      fontFamily: AppTheme.bodyFont,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: labelColor,
                      shadows: outlineShadows(AppColors.ink, 1))),
            ],
          ),
        ),
      ),
    );
  }
}
