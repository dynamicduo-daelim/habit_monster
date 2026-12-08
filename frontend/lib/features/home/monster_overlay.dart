import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_assets.dart';
import '../../core/constants/economy.dart';
import '../../core/state/game_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/pixel_icon.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/pixel_icons.dart';
import '../shell/game_action.dart';
import '../shell/main_shell.dart';
import 'home_parts.dart';
import '../../core/theme/app_theme.dart';

/// 교감 창에서 고른 행동. 말 걸기는 칸을 바꾸지 않는 한 번짜리 동작이라 없다.
enum _Tab { pet, feed, play }

/// 몬스터 정보 · 교감 창 (기획 2026-10-29-교감-창-개편 — 밤 보라 · 네모 픽셀).
/// 위에서부터 머리(이름 · Lv · EXP) → 무대(오른쪽 아래에 쓰다듬기 · 말 걸기) → 고른 행동의 칸 → 간식 · 놀아주기 → 가방 · 대화 상대.
/// - 간식: 물약을 무대의 몬스터에게 직접 끌어다 놓는다.
/// - 놀아주기: 무대가 길어지고, 무대를 휙 밀면(스와이프) 그 방향 · 세기대로 공이 날아가 몬스터가 뛰어가 잡는다 (첫 번째만 하루 1회 ♥+[Economy.playAffectionGain]).
/// - 쓰다듬기: 무대의 몬스터를 문지르면 게이지가 차고, 다 차면 하루 1회 ♥+[Economy.petAffectionGain].
/// - 말 걸기 · 톡 건드리기: 대사.
class MonsterOverlay extends StatefulWidget {
  const MonsterOverlay({
    super.key,
    required this.monster,
    required this.initialLine,
    required this.initialFeedOpen,
    required this.bobUp,
    required this.onClose,
    required this.onOpenShop,
  });
  final OwnedMonster monster;
  final String initialLine;

  /// 가방 · 상점에서 "주기"로 열었는지. 지금은 기본 칸이 간식이라 같지만, 부르는 쪽의 뜻을 남겨 둔다.
  final bool initialFeedOpen;
  final bool bobUp;
  final VoidCallback onClose;
  final VoidCallback onOpenShop;

  @override
  State<MonsterOverlay> createState() => _MonsterOverlayState();
}

class _Pop {
  _Pop(this.x);
  final double x;
  bool up = false;
}

class _Float {
  _Float(this.text, this.color, this.x);
  final String text;
  final Color color;
  final double x; // %
  bool up = false;
}

class _MonsterOverlayState extends State<MonsterOverlay> {
  /// 무대 높이 · 몬스터 크기: 310 · 140 → 360 · 124 (11-02, 사용자 "몬스터 살짝 작게, 맵을 더 많이").
  static const double _stageHeight = 320; // 12-08: 머리줄이 장면 위로 · 행동 네 칸 · 간식 줄까지 한 화면에 (전엔 360)

  /// 놀아주기 때 무대 높이 (기획 [가정] 430 — 시안 470은 360폭 화면에서 아래가 잘려서).
  static const double _playStageHeight = 430;
  static const double _monSize = 124;
  static const double _playMonSize = 94;

  /// 무대 위쪽 이만큼(비율)은 하늘 · 나무라 공을 던질 수 없다.
  static const double _groundTop = 0.4;
  static const Duration _ballFlight = Duration(milliseconds: 450);
  static const Duration _monRun = Duration(milliseconds: 700);

  final _rand = Random();
  final List<Timer> _timers = [];
  Timer? _hopTimer;
  Timer? _emoteTimer;
  Timer? _squishTimer;

  late String _lineText = widget.initialLine;

  /// 대사를 바꿀 때마다 1씩 — 같은 말이어도 말풍선이 톡 튀어 다시 보이게 (12-08 "다시 누르면 잘 안 뜨는 느낌").
  int _lineSeq = 0;
  String get _line => _lineText;
  set _line(String v) {
    _lineText = v;
    _lineSeq++;
  }
  _Tab _tab = _Tab.feed;
  String? _emote;

  /// 쓰다듬기 요청을 보내 놓고 응답을 기다리는 중 — 그동안의 문지름은 무시한다 (효과 · 요청이 여러 번 나가던 원인).
  bool _petting = false;
  double _jump = 0;
  bool _squish = false;
  double _rubProg = 0;

  /// 쓰다듬기를 끝낸 순간 무대 가운데에 크게 뜨는 "쓰다듬기 완료!" 도장 (11-26 — 완료한 느낌이 약하다는 피드백).
  /// 값이 바뀔 때마다 [_stampSeq]가 올라 도장 애니메이션을 처음부터 다시 그린다.
  String? _stamp;
  int _stampSeq = 0;
  double _rubAccum = 0;
  Offset? _last;
  Offset _hand = const Offset(205, 120);
  final List<_Pop> _pops = [];
  final List<_Float> _floats = [];

  /// 물약을 끄는 중 (무대에 "여기로" 표시).
  bool _dragging = false;

  // ---------- 공놀이 ----------
  /// 놀아주기에서 몬스터 발의 위치 (무대 안 px). null이면 가운데 아래.
  Offset? _monPos;

  /// 공의 위치 (무대 안 px). null이면 몬스터가 들고 있다.
  Offset? _ballPos;
  bool _throwing = false;
  bool _running = false;

  /// 스와이프 중인 손가락 위치 (조준선) · 시작 위치. null이면 조준 중이 아님.
  Offset? _aim;
  Offset? _aimStart;
  bool _faceRight = false;
  int _throws = 0;

  OwnedMonster get m => widget.monster;
  MonsterSpecies get sp => Catalog.speciesById(m.speciesId);
  GameState get _s => GameScope.read(context);
  MainShellState get _shell => MainShell.of(context);
  bool get _petMode => _tab == _Tab.pet && !m.pettedToday;

  void _later(int ms, VoidCallback fn) {
    _timers.add(Timer(Duration(milliseconds: ms), () {
      if (mounted) fn();
    }));
  }

  String _randomLine() {
    final lines = sp.lines[tierOf(m.affection)]!;
    return lines[_rand.nextInt(lines.length)];
  }

  // ---------- 연출 ----------
  void _hop(int n) {
    _hopTimer?.cancel();
    var k = 0;
    void step() {
      if (!mounted) return;
      if (k >= n * 2) {
        setState(() => _jump = 0);
        return;
      }
      setState(() => _jump = k.isEven ? -22 : 0);
      k++;
      _hopTimer = Timer(const Duration(milliseconds: 170), step);
    }

    step();
  }

  void _showEmote(String kind) {
    _emoteTimer?.cancel();
    setState(() => _emote = kind);
    _emoteTimer = Timer(const Duration(milliseconds: 1700), () {
      if (mounted) setState(() => _emote = null);
    });
  }

  String _tierEmote() => const {
        AffectionTier.low: 'sweat',
        AffectionTier.mid: 'note',
        AffectionTier.high: 'heart',
      }[tierOf(m.affection)]!;

  void _floatText(String text, Color color) {
    final f = _Float(text, color, 40.0 + _rand.nextInt(21));
    setState(() => _floats.add(f));
    _later(40, () => setState(() => f.up = true));
    _later(1100, () => setState(() => _floats.remove(f)));
  }

  void _toastTierUp(AffectionTier before) {
    final after = tierOf(m.affection);
    if (after != before) _shell.toast('${withWa(sp.name)} ${tierName(after)} 사이가 됐어요!');
  }

  // ---------- 동작 ----------
  void _select(_Tab t) {
    if (t == _Tab.pet && m.pettedToday) {
      _shell.toast('오늘은 이미 쓰다듬었어요 · 내일 또!');
      return;
    }
    _last = null;
    _rubAccum = 0;
    setState(() {
      _tab = t;
      // 공놀이를 떠나면 몬스터는 무대 가운데로 돌아온다
      if (t != _Tab.play) {
        _monPos = null;
        _ballPos = null;
        _running = false;
      }
    });
    if (t == _Tab.play) setState(() => _line = '공 던져 줘! 휙 밀어서!');
  }

  void _tapMon() {
    if (_petMode || _throwing) return;
    _hop(1);
    _showEmote(_tierEmote());
    setState(() => _line = _randomLine());
  }

  /// 말 걸기: 서버 모드면 서버 대사(`GET /monsters/{id}/line`), 아니거나 실패하면 앱 대사.
  Future<void> _talk() async {
    _hop(1); // 몸짓은 바로, 대사는 응답이 온 뒤
    _showEmote('dots');
    var line = await runGameAction(context, (r) => r.talk(m), onError: (_) {});
    if (!mounted) return;
    if (line == null) {
      // 방금 한 말과 다른 말로 (몇 번 다시 골라 본다)
      line = _randomLine();
      for (var i = 0; i < 4 && line == _line; i++) {
        line = _randomLine();
      }
    }
    // 말 걸기는 위 말풍선 하나로만 (12-08 — 머리 위 감정 말풍선이 겹쳐 이중으로 보였음)
    _emoteTimer?.cancel();
    setState(() {
      _emote = null;
      _line = line!;
    });
  }

  /// 스와이프로 던지기: 손을 뗀 순간의 빠르기(없으면 민 거리)를 방향 · 세기로 써서 떨어질 곳을 정한다.
  /// 위로 밀면 멀리(무대 안쪽), 옆으로 밀면 옆으로. 너무 약하면 던지지 않는다.
  void _swipeThrow(Offset velocity, Offset pushed, Size size) {
    if (_throwing) return;
    final dir = velocity.distance >= 150 ? velocity * 0.35 : pushed * 2.2;
    if (dir.distance < 40) {
      setState(() => _line = '더 세게 휙 던져 줘!');
      return;
    }
    // 아무리 세게 던져도 무대 높이만큼만 날아간다
    final flight = dir.distance > size.height ? dir / dir.distance * size.height : dir;
    _throwTo(_heldBall(size) + flight, size);
  }

  /// 몬스터가 들고 있는 공의 위치 (무대 안 px).
  Offset _heldBall(Size size) {
    final feet = _monPos ?? _homeFeet(size);
    return feet + const Offset(_playMonSize * 0.3, -_playMonSize * 0.35);
  }

  /// 공을 [p] 근처의 땅으로 던진다 → 공이 날아가고 → 몬스터가 뛰어가 잡는다.
  /// 오늘 처음 잡으면 놀아주기 보상(하루 1회 ♥+[Economy.playAffectionGain])을 받고, 그 뒤로는 서버를 부르지 않고 놀기만 한다.
  void _throwTo(Offset p, Size size) {
    if (_throwing) return;
    final x = p.dx.clamp(_playMonSize / 2, size.width - _playMonSize / 2);
    final y = p.dy.clamp(size.height * _groundTop + _playMonSize * 0.4, size.height - 14);
    final target = Offset(x, y);
    final from = _monPos ?? _homeFeet(size);
    setState(() {
      _throwing = true;
      _ballPos = target;
      _faceRight = x > from.dx;
      _line = '…!';
    });
    _later(_ballFlight.inMilliseconds, () => setState(() {
          _running = true;
          _monPos = target;
        }));
    _later(_ballFlight.inMilliseconds + _monRun.inMilliseconds, _caught);
  }

  Future<void> _caught() async {
    const lines = ['잡았다!', '또 던져 줘!', '헤헤, 내가 빨랐지?'];
    setState(() {
      _running = false;
      _ballPos = null;
      _throws++;
      _line = lines[(_throws - 1) % lines.length];
    });
    _hop(1);
    _showEmote('note');
    if (m.playedToday) {
      _throwing = false;
      return;
    }
    final before = tierOf(m.affection);
    final gain = await runGameAction(context, (r) => r.play(m));
    if (!mounted) return;
    _throwing = false;
    if (gain == null) return;
    if (gain > 0) {
      setState(() {});
      _floatText('호감도 +$gain', AppColors.tierHigh);
      _toastTierUp(before);
    }
  }

  /// 손으로 문지르기: 몬스터 위를 문지른 거리만큼 게이지가 차고, 다 차면 오늘의 쓰다듬기 완료.
  void _rubAt(Offset p, Size stage) {
    if (!_petMode || _petting) return;
    final last = _last;
    _last = p;
    final onMon = p.dx > stage.width * 0.25 && p.dx < stage.width * 0.75 && p.dy > stage.height * 0.3;
    var prog = _rubProg;
    var squish = _squish;
    if (last != null && onMon) {
      final d = (p - last).distance;
      prog = min(100, _rubProg + d / 6);
      _rubAccum += d;
      if (_rubAccum >= 90) {
        _rubAccum = 0;
        squish = true;
        _squishTimer?.cancel();
        _squishTimer = Timer(const Duration(milliseconds: 180), () {
          if (mounted) setState(() => _squish = false);
        });
      }
    }
    setState(() {
      _hand = p;
      _rubProg = prog;
      _squish = squish;
    });
    if (prog >= 100) _finishPet(stage);
  }

  Future<void> _finishPet(Size stage) async {
    if (_petting) return;
    _petting = true;
    final before = tierOf(m.affection);
    // 몸짓 · 표정은 바로 보여 주고, 호감도 수치는 서버 응답 뒤에
    final pops = [for (var i = 0; i < 3; i++) _Pop(stage.width / 2 - 34 + i * 24)];
    setState(() {
      _squish = true;
      _pops
        ..clear()
        ..addAll(pops);
    });
    _showEmote('heart');
    _hop(2);
    HapticFeedback.mediumImpact(); // 손에 "톡" — 완료한 느낌
    _later(40, () => setState(() {
          for (final p in _pops) {
            p.up = true;
          }
        }));
    _later(900, () => setState(() {
          _pops.clear();
          _squish = false;
        }));
    final gain = await runGameAction(context, (r) => r.pet(m));
    if (!mounted) return;
    setState(() => _rubProg = 0); // 실패해도 게이지를 비워서, 다시 문질러야 다시 보낸다
    _petting = false;
    if (gain == null) return;
    setState(() {
      _line = _randomLine();
      _stamp = gain > 0 ? '♥ +$gain' : '♥ 최대';
      _stampSeq++;
    });
    final seq = _stampSeq;
    _later(1700, () {
      if (_stampSeq == seq) setState(() => _stamp = null);
    });
    if (tierOf(m.affection) != before) {
      _toastTierUp(before);
    } else if (gain > 0) {
      _shell.toast('호감도 +$gain · 내일 또 쓰다듬어 주세요');
    } else {
      _shell.toast('호감도 최대! 기분 좋아 보여요');
    }
  }

  Future<void> _feed(ShopItem item) async {
    final s = _s;
    if ((s.inventory[item.id] ?? 0) <= 0) return;
    if (item.isSnack) return _feedSnack(item);
    if (m.level >= Economy.finalEvolutionLevel) {
      _shell.toast('이미 최종형이에요');
      return;
    }
    final before = m.level;
    _hop(1); // 몸짓은 바로
    _showEmote('note');
    final ups = await runGameAction(context, (r) => r.feed(m, item));
    if (ups == null || ups < 0 || !mounted) return;
    setState(() => _line = '냠냠! 맛있다!');
    _showEmote('heart');
    _floatText('+${item.exp} EXP', AppColors.expBlue);
    final evolved = (before < Economy.firstEvolutionLevel && m.level >= Economy.firstEvolutionLevel) ||
        (before < Economy.finalEvolutionLevel && m.level >= Economy.finalEvolutionLevel);
    if (evolved) {
      _shell.toast('진화! ${m.stage}이 되었어요');
    } else if (m.level > before) {
      _shell.toast('레벨 업! Lv.${m.level}');
    } else {
      _shell.toast('+${item.exp} EXP');
    }
  }

  /// 쿠키: EXP 없이 하루 첫 번째에만 호감도 (D-79). 그 뒤로는 먹기만 한다.
  Future<void> _feedSnack(ShopItem item) async {
    final tierBefore = tierOf(m.affection);
    final affBefore = m.affection;
    _hop(1); // 몸짓은 바로
    _showEmote('note');
    final ok = await runGameAction(context, (r) => r.feed(m, item));
    if (ok == null || ok < 0 || !mounted) return;
    final gain = m.affection - affBefore;
    setState(() => _line = '냠냠! 쿠키 맛있다!');
    _showEmote('heart');
    if (gain > 0) {
      _floatText('호감도 +$gain', AppColors.tierHigh);
      if (tierOf(m.affection) != tierBefore) {
        _toastTierUp(tierBefore);
      } else {
        _shell.toast('호감도 +$gain · 쿠키는 하루 한 번만 호감도가 올라요');
      }
    } else {
      _shell.toast(m.affection >= Economy.maxAffection ? '호감도 최대! 맛있게 먹었어요' : '맛있게 먹었어요 · 호감도는 내일 또!');
    }
  }

  Future<void> _toBag() async {
    final s = _s;
    if (s.fieldMonsters.length <= 1) {
      _shell.toast('필드에 1마리는 남겨둬요');
      return;
    }
    final ok = await runGameAction(context, (r) => r.moveMonster(m, toField: false));
    if (ok != true || !mounted) return;
    _shell.toast('가방에 넣었어요');
    widget.onClose();
  }

  Future<void> _makePartner() async {
    final ok = await runGameAction(context, (r) async {
      await r.setPartner(m);
      return true;
    });
    if (ok != true || !mounted) return;
    _shell.toast('${withWa(sp.name)} 대화해요');
  }

  @override
  void dispose() {
    for (final t in [..._timers, _hopTimer, _emoteTimer, _squishTimer]) {
      t?.cancel();
    }
    super.dispose();
  }

  // ---------- 화면 ----------
  @override
  Widget build(BuildContext context) {
    final s = GameScope.of(context);
    final cat = Catalog.category(sp.categoryId);
    return HomeOverlay(
      onClose: widget.onClose,
      maxHeightFactor: 0.98,
      // 밝은 판 (12-08 시안 — 홈 · 습관과 같은 흰 판, 전엔 남색 · 갈색 칸)
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.homePanel,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                physics: _petMode ? const NeverScrollableScrollPhysics() : null,
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 맨 위 필드 장면 + 그 위 검정 반투명 머리줄 (12-08 시안 그대로)
                    _stage(cat),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                    _bars(),
                    const SizedBox(height: 14),
                    _actions(),
                    const SizedBox(height: 12),
                    switch (_tab) {
                      _Tab.feed => _feedPanel(s),
                      _Tab.play => _playPanel(),
                      _Tab.pet => _petPanel(),
                    },
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(child: _pill('가방에 넣기', _toBag, filled: false)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _pill(
                            s.chatPartnerUid == m.uid ? '지금 대화 상대' : '대화 상대로',
                            _makePartner,
                            semantic: s.chatPartnerUid == m.uid ? '대화 상대 ✓' : '대화 상대로',
                          ),
                        ),
                      ],
                    ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 아래 둥근 버튼: 진한 보라(기본) · 테두리만([filled] false).
  Widget _pill(String label, VoidCallback onTap, {bool filled = true, String? semantic}) => Semantics(
        button: true,
        label: semantic ?? label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: filled ? AppColors.purpleDeep : AppColors.white,
              borderRadius: BorderRadius.circular(24),
              border: filled ? null : Border.all(color: AppColors.habitLine, width: 2),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700, color: filled ? AppColors.white : AppColors.habitMuted)),
          ),
        ),
      );

  /// 장면 위 머리줄: 검정 반투명 알약(이름 · Lv · 분야) + 둥근 닫기 (12-08 시안).
  Widget _titleBar(HabitCategory cat) {
    const glass = Color(0xC70F0D1C); // nightDeep 78%
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: glass, borderRadius: BorderRadius.circular(22)),
            child: Row(
              children: [
                Flexible(
                  child: Text(sp.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontFamily: AppTheme.pixelFont, fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.offWhite)),
                ),
                const SizedBox(width: 8),
                Text('Lv.${m.level}',
                    style: const TextStyle(
                        fontFamily: AppTheme.pixelFont, fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.gold)),
                const Spacer(),
                _chip(cat.type, AppColors.yellowButton, AppColors.purpleDeep,
                    icon: PixelIcon(layers: PixelIcons.category[cat.id]!, size: 12)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: '닫기',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onClose,
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: glass,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.nightLine2, width: 2),
              ),
              child: const Icon(Icons.close_rounded, size: 22, color: AppColors.text),
            ),
          ),
        ),
      ],
    );
  }

  /// 호감도 · EXP 막대 (진화까지 남은 레벨은 보여 주지 않는다 — 기획).
  Widget _bars() {
    final t = tierOf(m.affection);
    Widget bar(String label, Color fill, double v, String right) => Row(
          children: [
            SizedBox(
                width: 46,
                child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: fill))),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Container(
                  height: 10,
                  color: AppColors.habitSoft,
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                      widthFactor: v.clamp(0.0, 1.0), heightFactor: 1, child: ColoredBox(color: fill)),
                ),
              ),
            ),
            SizedBox(
              width: 78,
              child: Text(right,
                  textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, color: AppColors.habitMuted)),
            ),
          ],
        );
    return Column(
      children: [
        bar('호감도', AppColors.tierHigh, m.affection / Economy.maxAffection, '${m.affection} · ${tierName(t)}'),
        const SizedBox(height: 8),
        bar('EXP', AppColors.expBlue, m.exp / Economy.expPerLevel, '${formatNum(m.exp)} / ${Economy.expPerLevel}'),
      ],
    );
  }

  Widget _chip(String text, Color bg, Color fg, {Widget? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[icon, const SizedBox(width: 4)],
          Text(text,
              style: TextStyle(fontFamily: AppTheme.pixelFont, fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
        ],
      ),
    );
  }

  /// 공놀이를 안 할 때 몬스터 발의 위치: 무대 가운데 아래.
  /// 몬스터가 서 있는 자리(발 위치): 무대 한가운데 (11-02, 사용자 "중간에 위치하게" — 전엔 바닥에 붙어 있었다).
  Offset _homeFeet(Size size) {
    final mon = _tab == _Tab.play ? _playMonSize : _monSize;
    // 12-08: 위에 머리줄 · 말풍선이 생겨서, 공놀이가 아니면 아래 안내 띠 바로 위에 선다
    if (_tab != _Tab.play) return Offset(size.width / 2, size.height - 34);
    return Offset(size.width / 2, (size.height + mon) / 2);
  }

  Widget _stage(HabitCategory cat) {
    final play = _tab == _Tab.play;
    final height = play ? _playStageHeight : _stageHeight;
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth - 6, height - 6); // 테두리 안쪽
      final monSize = play ? _playMonSize : _monSize;
      final feet = _monPos ?? _homeFeet(size);
      final monBob = _squish ? 0.0 : (widget.bobUp ? -4.0 : 0.0);
      // 배경은 홈 필드 그림을 무대 너비에 맞추고, 나무 조금 위부터 보이게 (위아래 위치만 계산)
      final imgH = box.maxWidth / AppAssets.homeFieldW * AppAssets.homeFieldH;
      final top = imgH * (AppAssets.homeFieldGrassTop - 0.1);
      final alignY = imgH > size.height ? (2 * top / (imgH - size.height) - 1).clamp(-1.0, 1.0) : 0.0;
      // 그림의 기본 방향과 반대로 뛰어가면 뒤집는다
      final flip = (_monPos != null) && (_faceRight == sp.facesLeft);

      final body = Transform.translate(
        offset: Offset(0, _jump),
        child: Semantics(
          button: true,
          label: '${sp.name} 톡 건드리기',
          child: GestureDetector(
            onTap: _petMode || play ? null : _tapMon,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                Transform.translate(
                  offset: Offset(0, monBob),
                  child: Transform.scale(
                    scaleX: _squish ? 1.08 : 1,
                    scaleY: _squish ? 0.9 : 1,
                    alignment: Alignment.bottomCenter,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.diagonal3Values(flip ? -1 : 1, 1, 1),
                      child: PixelImage(sp.assetAt(m.level),
                          width: monSize, height: monSize, alignment: Alignment.bottomCenter),
                    ),
                  ),
                ),
                // 감정 말풍선은 머리 오른쪽 옆에 (12-08 — 위에 두면 대사 말풍선과 겹쳤다)
                if (_emote != null)
                  Positioned(
                    top: 4,
                    right: -30,
                    child: _EmoteBubble(kind: _emote!),
                  ),
              ],
            ),
          ),
        ),
      );
      // 간식: 물약을 몬스터 위로 끌어다 놓으면 먹는다
      final monster = DragTarget<ShopItem>(
        onAcceptWithDetails: (d) => _feed(d.data),
        builder: (context, candidates, _) => AnimatedScale(
          scale: candidates.isNotEmpty ? 1.08 : 1,
          duration: const Duration(milliseconds: 120),
          alignment: Alignment.bottomCenter,
          child: body,
        ),
      );
      final ballSize = play ? 26.0 : 0.0;
      final ball = _ballPos ?? feet + Offset(monSize * 0.3, -monSize * 0.35);

      Widget stage = AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        height: height,
        decoration: BoxDecoration(
          color: AppColors.sky,
          border: Border.all(color: _petMode ? AppColors.gold : AppColors.sky, width: 3),
        ),
        child: ClipRect(
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(
                child: PixelImage(AppAssets.homeField, fit: BoxFit.fitWidth, alignment: Alignment(0, alignY)),
              ),
              // 몬스터 그림자
              AnimatedPositioned(
                duration: _running ? _monRun : Duration.zero,
                curve: Curves.easeOutCubic,
                left: feet.dx - monSize * 0.4,
                top: feet.dy - 7,
                child: Container(
                  width: monSize * 0.8,
                  height: 12,
                  decoration: BoxDecoration(
                    color: AppColors.ink.withValues(alpha: _jump != 0 ? 0.12 : 0.25),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              if (_dragging)
                Positioned(
                  left: feet.dx - 70,
                  top: feet.dy - monSize - 26,
                  width: 140,
                  child: IgnorePointer(child: Center(child: _stageTag('여기로 끌어다 놓아요'))),
                ),
              // 몬스터
              AnimatedPositioned(
                duration: _running ? _monRun : Duration.zero,
                curve: Curves.easeOutCubic,
                left: feet.dx - monSize / 2,
                top: feet.dy - monSize,
                child: monster,
              ),
              if (play)
                AnimatedPositioned(
                  duration: _ballPos != null ? _ballFlight : Duration.zero,
                  curve: Curves.easeOut,
                  left: ball.dx - ballSize / 2,
                  top: ball.dy - ballSize,
                  child: IgnorePointer(
                    child: PixelIcon(
                        layers: PixelIcons.toyBall, size: ballSize, outline: 1.5, outlineColor: AppColors.ink),
                  ),
                ),
              if (play && _aim != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _AimPainter(from: _heldBall(size), to: _aim!)),
                  ),
                ),
              // 머리줄 (이름 · Lv · 분야 · 닫기) — 장면 위에 떠 있다
              Positioned(left: 12, right: 12, top: 12, child: _titleBar(cat)),
              // 대사 말풍선
              Positioned(
                left: 12,
                right: 12,
                top: 66,
                child: IgnorePointer(
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.bottomCenter,
                    children: [
                      TweenAnimationBuilder<double>(
                        key: ValueKey(_lineSeq),
                        tween: Tween(begin: 0.86, end: 1),
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutBack,
                        builder: (context, k, child) =>
                            Transform.scale(scale: k, alignment: Alignment.topCenter, child: child),
                        child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.purpleDeep, width: 3),
                        ),
                        child: Text(_line,
                            style: const TextStyle(
                                fontSize: 13, height: 1.5, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
                      ),
                      ),
                    ],
                  ),
                ),
              ),
              for (final p in _pops)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 800),
                  left: p.x,
                  top: p.up ? feet.dy - monSize - 30 : feet.dy - monSize + 30,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 800),
                    opacity: p.up ? 0 : 1,
                    child: const PixelIcon(
                      layers: [PixelLayer(PixelIcons.heart, AppColors.tierHigh)],
                      size: 20,
                      outline: 1.5,
                      outlineColor: AppColors.ink,
                    ),
                  ),
                ),
              if (_stamp != null)
                Positioned(
                  left: 0,
                  right: 0,
                  top: feet.dy - monSize - 64,
                  child: IgnorePointer(
                    child: Center(
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey(_stampSeq),
                        tween: Tween(begin: 1.8, end: 1),
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.elasticOut,
                        builder: (context, k, child) => Transform.scale(scale: k, child: child),
                        child: Transform.rotate(angle: -0.08, child: _PetStamp(gain: _stamp!)),
                      ),
                    ),
                  ),
                ),
              for (final f in _floats)
                AnimatedPositioned(
                  duration: const Duration(seconds: 1),
                  left: size.width * f.x / 100,
                  top: f.up ? feet.dy - monSize - 20 : feet.dy - monSize + 30,
                  child: AnimatedOpacity(
                    duration: const Duration(seconds: 1),
                    opacity: f.up ? 0 : 1,
                    child: Text(f.text,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: f.color,
                          shadows: outlineShadows(AppColors.ink),
                        )),
                  ),
                ),
              if (_petMode)
                Positioned(
                  left: _hand.dx - 20,
                  top: _hand.dy - 22,
                  child: IgnorePointer(
                    child: Transform.rotate(
                      angle: (widget.bobUp ? -12 : 8) * pi / 180,
                      child:
                          const PixelIcon(layers: PixelIcons.hand, size: 40, outline: 2, outlineColor: AppColors.ink),
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Container(
                    color: AppColors.ink.withValues(alpha: 0.72),
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    alignment: Alignment.center,
                    child: Text(_stageHint(),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.text)),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      Offset inner(Offset local) => local - const Offset(3, 3);
      if (play) {
        // 무대 위에서는 손가락을 대는 즉시 공 던지기가 이긴다 (창 스크롤에 빼앗기지 않게)
        return Semantics(
          label: '무대를 밀어 공 던지기',
          container: true,
          child: RawGestureDetector(
            key: const ValueKey('play_stage'),
            behavior: HitTestBehavior.opaque,
            gestures: {
              _EagerPan: GestureRecognizerFactoryWithHandlers<_EagerPan>(
                _EagerPan.new,
                (r) {
                  r.onStart = (d) {
                    _aimStart = inner(d.localPosition);
                    setState(() => _aim = _aimStart);
                  };
                  r.onUpdate = (d) {
                    setState(() => _aim = inner(d.localPosition));
                  };
                  r.onEnd = (d) {
                    final pushed = (_aim ?? Offset.zero) - (_aimStart ?? Offset.zero);
                    setState(() => _aim = null);
                    _swipeThrow(d.velocity.pixelsPerSecond, pushed, size);
                  };
                  r.onCancel = () {
                    setState(() => _aim = null);
                  };
                },
              ),
            },
            child: stage,
          ),
        );
      }
      if (!_petMode) return stage;
      // 쓰다듬기 중: 마우스를 올려 움직이거나, 손가락으로 문지른다.
      return MouseRegion(
        cursor: SystemMouseCursors.none,
        onHover: (e) => _rubAt(inner(e.localPosition), size),
        onExit: (_) => _last = null,
        child: GestureDetector(
          onPanStart: (d) {
            _last = null;
            _rubAt(inner(d.localPosition), size);
          },
          onPanUpdate: (d) => _rubAt(inner(d.localPosition), size),
          onPanEnd: (_) => _last = null,
          child: stage,
        ),
      );
    });
  }

  String _stageHint() => switch (_tab) {
        _Tab.feed => _dragging ? '몬스터 위에 놓으면 먹어요' : '아래 간식을 누르거나 몬스터에게 끌어다 주세요',
        _Tab.play => _throwing ? '공을 쫓아가는 중…' : (_aim != null ? '놓으면 휙!' : '무대를 휙 밀어서 공을 던져요'),
        _Tab.pet => m.pettedToday ? '오늘은 이미 쓰다듬었어요' : '몬스터를 문질러 쓰다듬어 주세요',
      };

  Widget _stageTag(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: AppColors.gold, border: Border.all(color: AppColors.ink, width: 2)),
        child: Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.brownText)),
      );

  /// 아래 칸들의 공통 틀 (흰 카드: 제목 + 설명 + 내용).
  Widget _panel(String title, String hint, Widget child) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.habitPanel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.habitLine, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(hint,
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.habitMuted)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  /// 간식 주기 (12-08 "간식 주기가 답답함"): 물약 3 · 쿠키를 한 줄 네 칸으로, 누르면 바로 준다 (끌어다 놓아도 됨).
  Widget _feedPanel(GameState s) {
    final short = Catalog.feedItems.any((it) => (s.inventory[it.id] ?? 0) <= 0);
    final all = [...Catalog.items, Catalog.cookie];
    return _panel(
      '간식 주기',
      '눌러서 바로 · 끌어서 줘도 돼요',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (var i = 0; i < all.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _feedTile(s, all[i])),
              ],
            ],
          ),
          if (short)
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onOpenShop,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 36),
                  alignment: Alignment.centerRight,
                  child: const Text('간식이 부족해요? 상점 가기 ▶',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.purple)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _feedTile(GameState s, ShopItem it) {
    final n = s.inventory[it.id] ?? 0;
    final sub = it.isSnack ? (m.fedToday ? '♥ 받음' : '♥+${it.affection}') : '+${it.exp}';
    Widget tile({bool lifted = false}) => Opacity(
          opacity: n > 0 ? 1 : 0.45,
          child: Container(
            height: 84,
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: lifted ? AppColors.purple : AppColors.habitLine, width: 2),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PixelImage(it.asset, height: 28),
                      const SizedBox(height: 3),
                      Text(it.short,
                          maxLines: 1,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
                      Text(it.isSnack ? sub : '$sub EXP',
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: 10.5, color: it.isSnack ? AppColors.tierHigh : AppColors.habitMuted)),
                    ],
                  ),
                ),
                Positioned(
                  right: -4,
                  top: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: AppColors.purpleDeep, borderRadius: BorderRadius.circular(999)),
                    child: Text('×$n',
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.white)),
                  ),
                ),
              ],
            ),
          ),
        );
    final tile0 = Semantics(
      button: true,
      label: '${it.name} 먹이기',
      excludeSemantics: true,
      onTap: n > 0 ? () => _feed(it) : null,
      child: GestureDetector(
        key: ValueKey('feed_${it.id}'),
        onTap: n > 0 ? () => _feed(it) : null,
        child: tile(),
      ),
    );
    if (n <= 0) return tile0;
    // 끌어다 주기도 그대로 (Draggable은 손가락을 대는 즉시 시작해서 창 스크롤보다 먼저 잡는다)
    return Draggable<ShopItem>(
      data: it,
      onDragStarted: () => setState(() => _dragging = true),
      onDragEnd: (_) => setState(() => _dragging = false),
      // 끄는 그림은 손가락 위에. 기본값은 칸에서 잡은 자리만큼 떨어져 그려져서, 칸 왼쪽의 아이콘을 정확히 잡아야만 맞았다.
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: Transform.rotate(angle: -0.2, child: PixelImage(it.asset, height: 48)),
      ),
      childWhenDragging: Opacity(opacity: 0.5, child: tile(lifted: true)),
      child: tile0,
    );
  }

  /// 옅은 알약 (완료 · 횟수 표시).
  Widget _tag(String text, {bool done = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: done ? AppColors.gradeGoodBg : AppColors.habitSoft,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: done ? AppColors.gradeGoodInk : AppColors.purpleDeep)),
      );

  Widget _playPanel() {
    return _panel(
      '놀아주기',
      m.playedToday ? '오늘 보상은 받았어요 · 계속 놀 수 있어요' : '처음 잡으면 호감도 +${Economy.playAffectionGain}',
      Row(
        children: [
          const PixelIcon(layers: PixelIcons.toyBall, size: 28, outline: 1.5, outlineColor: AppColors.ink),
          const SizedBox(width: 10),
          _tag(m.playedToday ? '오늘 ♥+${Economy.playAffectionGain} 받음' : '하루 1번 ♥+${Economy.playAffectionGain}',
              done: m.playedToday),
          const Spacer(),
          Text('던진 횟수 $_throws', style: const TextStyle(fontSize: 12, color: AppColors.habitMuted)),
        ],
      ),
    );
  }

  Widget _petPanel() {
    if (m.pettedToday) {
      return _panel('쓰다듬기', '내일 또 쓰다듬어 주세요', Align(alignment: Alignment.centerLeft, child: _tag('오늘 쓰다듬기 완료!', done: true)));
    }
    return _panel(
      '쓰다듬기',
      '하루 1번 · 호감도 +${Economy.petAffectionGain}',
      Row(
        children: [
          Text('${_rubProg.round()}%',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
          const SizedBox(width: 10),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Container(
                height: 12,
                color: AppColors.habitSoft,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: _rubProg / 100,
                  heightFactor: 1,
                  child: const ColoredBox(color: AppColors.tierHigh),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 행동 네 칸 (12-08 시안): 쓰다듬기 · 간식 · 놀아주기 · 말 걸기. 고른 칸은 보라 테두리, 오늘 끝낸 건 옅은 보라 바탕.
  Widget _actions() {
    final items = <(String, Widget, String, bool, bool, VoidCallback)>[
      (
        '쓰다듬기',
        const PixelIcon(layers: PixelIcons.actionPet, size: 26, outline: 1.5, outlineColor: AppColors.ink),
        m.pettedToday ? '오늘 완료' : '하루 ♥+${Economy.petAffectionGain}',
        _tab == _Tab.pet,
        m.pettedToday,
        () => _select(_tab == _Tab.pet ? _Tab.feed : _Tab.pet),
      ),
      (
        '간식',
        PixelImage(Catalog.items.first.asset, height: 26),
        m.fedToday ? '쿠키 ♥ 받음' : '첫 쿠키 ♥+${Catalog.cookie.affection}',
        _tab == _Tab.feed,
        false,
        () => _select(_Tab.feed),
      ),
      (
        '놀아주기',
        const PixelIcon(layers: PixelIcons.toyBall, size: 26, outline: 1.5, outlineColor: AppColors.ink),
        m.playedToday ? '오늘 완료' : '하루 ♥+${Economy.playAffectionGain}',
        _tab == _Tab.play,
        m.playedToday,
        () => _select(_tab == _Tab.play ? _Tab.feed : _Tab.play), // 다시 누르면 공놀이를 접는다
      ),
      (
        '말 걸기',
        const PixelIcon(layers: PixelIcons.actionTalk, size: 26, outline: 1.5, outlineColor: AppColors.ink),
        '한마디 듣기',
        false,
        false,
        _talk,
      ),
    ];
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Builder(builder: (_) {
              final (label, icon, sub, on, done, onTap) = items[i];
              return Semantics(
                button: true,
                selected: on,
                label: label,
                excludeSemantics: true,
                onTap: onTap,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    height: 84,
                    decoration: BoxDecoration(
                      color: done && !on ? AppColors.habitSoft : AppColors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: on ? AppColors.purple : AppColors.habitLine, width: on ? 3 : 2),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(width: 28, height: 28, child: Center(child: icon)),
                        const SizedBox(height: 4),
                        Text(label,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(sub, style: const TextStyle(fontSize: 10.5, color: AppColors.habitMuted)),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

/// 몬스터 머리 위 감정 말풍선 (34×30).
class _EmoteBubble extends StatelessWidget {
  const _EmoteBubble({required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 34,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.cream,
            border: Border.all(color: AppColors.ink, width: 3),
          ),
          child: PixelIcon(layers: [PixelIcons.emotes[kind]!], size: 18),
        ),
        const Positioned(left: 10, bottom: -5, child: BubbleTail(color: AppColors.cream, width: 8)),
      ],
    );
  }
}

/// 손가락을 대자마자 이기는 끌기 인식기 — 놀아주기 무대에서 창 스크롤보다 먼저 공 던지기를 잡는다.
class _EagerPan extends PanGestureRecognizer {
  _EagerPan() : super(supportedDevices: null);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// 스와이프 중 공에서 손가락까지 점선 조준선.
class _AimPainter extends CustomPainter {
  _AimPainter({required this.from, required this.to});
  final Offset from;
  final Offset to;

  @override
  void paint(Canvas canvas, Size size) {
    final d = to - from;
    final len = d.distance;
    if (len < 4) return;
    final unit = d / len;
    final paint = Paint()
      ..color = AppColors.white
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.square;
    for (double t = 0; t < len; t += 14) {
      canvas.drawLine(from + unit * t, from + unit * min(t + 7, len), paint);
    }
    canvas.drawCircle(to, 7, Paint()..color = AppColors.gold);
  }

  @override
  bool shouldRepaint(_AimPainter old) => old.from != from || old.to != to;
}

/// 쓰다듬기를 끝낸 순간 무대에 찍히는 도장: "쓰다듬기 완료!" + 오른 호감도.
class _PetStamp extends StatelessWidget {
  const _PetStamp({required this.gain});
  final String gain;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.tierHigh, width: 4),
        boxShadow: const [BoxShadow(color: AppColors.ink, offset: Offset(4, 4))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('쓰다듬기 완료!',
              style: TextStyle(fontFamily: AppTheme.pixelFont, fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.brownText)),
          const SizedBox(height: 2),
          Text(gain, style: const TextStyle(fontFamily: AppTheme.pixelFont, fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.tierHigh)),
        ],
      ),
    );
  }
}
