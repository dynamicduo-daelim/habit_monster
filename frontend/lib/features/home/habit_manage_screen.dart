import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/constants/economy.dart';
import '../../core/state/game_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/category_icon.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../core/widgets/popup_card.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/pixel_icons.dart';
import '../../core/widgets/pixel_icon.dart';
import '../habits/home_scene.dart';
import '../onboarding/onboarding_controller.dart';
import '../shell/game_action.dart';
import '../../core/theme/app_theme.dart';

/// 습관 관리: 새 습관 빠른 추가(한 화면) ↔ 내 습관 목록(그만두기).
/// 홈의 "습관" 아이콘 · 습관 탭에서 [startAdding]으로 열면 바로 새 습관 화면 (자리가 꽉 찼으면 목록).
/// 바로 열었으면 등록 뒤 화면을 닫고 안내 문구를 돌려준다 (부르는 쪽이 토스트) — 기획 2026-11-26-습관-빠른-추가.
/// 입력 값(분야 · 이름 · 재는 방법 · 목표 · 기간)은 온보딩과 같은 [OnboardingController]의 draft를 쓴다.
class HabitManageScreen extends StatefulWidget {
  const HabitManageScreen({super.key, this.startAdding = false});

  /// 열자마자 새 습관 화면으로 (자리가 남았을 때).
  final bool startAdding;

  /// 새 습관 화면을 열고, 등록하면 안내 문구를 받는다 (닫기만 하면 null).
  static Future<String?> open(BuildContext context) =>
      Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const HabitManageScreen(startAdding: true)));

  @override
  State<HabitManageScreen> createState() => _HabitManageScreenState();
}

class _HabitManageScreenState extends State<HabitManageScreen> {
  late final OnboardingController _c = OnboardingController(onToast: _toast);
  Timer? _toastTimer;
  String? _toastText;
  bool _ready = false;
  bool _busy = false;

  /// 새 습관 화면을 보는 중인지 (아니면 목록).
  bool _adding = false;

  /// 펼친 추천 번호 (없으면 null) · 직접 적는 중인지.
  int? _preset;
  bool _custom = false;

  /// 방금 등록한 습관 이름 — 루틴몬이 잠깐 기뻐한 뒤 닫는다 (11-27 시안 B).
  String? _celebrate;

  /// 장면 위 직접 적기 칸 — 추천을 펼쳐도 추천 이름이 여기 들어오지 않게 따로 둔다 (11-27).
  final TextEditingController _typed = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final s = GameScope.read(context);
    // 지금 열려 있는 카테고리에서만 고를 수 있다.
    _c.picked.addAll(s.pickedCategories);
    _c.addListener(_onChange);
    _typed.addListener(_onChange);
    if (widget.startAdding && s.canAddHabit) _startAdd();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  void _toast(String text) {
    _toastTimer?.cancel();
    setState(() => _toastText = text);
    _toastTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _toastText = null);
    });
  }

  void _resetDraft() {
    _preset = null;
    _custom = false;
    _c.draftName.clear();
    _c.draftPeriod = 1; // 30일
  }

  void _startAdd() {
    _resetDraft();
    if (_c.picked.isNotEmpty) _c.pickDraftCategory(_c.draftCategory ?? _c.picked.first);
    _adding = true;
  }

  void _pickCategory(String id) {
    _resetDraft(); // 직접 적기 칸(_typed)은 따로라 분야를 바꿔도 남는다
    _c.pickDraftCategory(id);
  }

  void _pickPreset(int i, (String, int, double) p) {
    if (GameScope.read(context).hasHabitNamed(p.$1)) {
      _toast('이미 있는 습관이에요 · ${p.$1}');
      return;
    }
    // 같은 줄을 다시 누르면 접는다. 다른 줄이면 그 줄을 펼친다 (11-27 — 아래 창 대신 그 자리에서)
    if (_preset == i) {
      setState(() {
        _preset = null;
        _c.draftName.clear();
      });
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _preset = i;
    _custom = false;
    _c.pickPreset(p);
  }

  /// 맨 위 칸에 직접 적고 [만들기] (또는 자판의 완료) → 확인 창 (11-26 — 직접 적기를 더 쉽게).
  void _pickTyped() {
    if (_typed.text.trim().isEmpty) return;
    if (GameScope.read(context).hasHabitNamed(_typed.text)) {
      _toast('이미 있는 습관이에요');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _preset = null;
    _custom = false;
    _c.draftName.text = _typed.text.trim();
    _c.pickMeasure(0);
    _openSheet();
  }

  /// 고른 습관의 확인 창 (아래에서 올라옴). 등록하기를 누르면 창을 닫고 등록한다.
  Future<void> _openSheet() async {
    final submit = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.black.withValues(alpha: 0.5),
      builder: (ctx) => _DraftSheet(c: _c, custom: _custom, chooseCategory: _preset == null, onSubmit: () => Navigator.of(ctx).pop(true)),
    );
    if (submit == true && mounted) {
      await _submit();
    } else if (mounted) {
      setState(() {
        if (_preset != null) _c.draftName.clear(); // 추천을 골랐다 닫으면 위 칸에 추천 이름이 남지 않게
        _preset = null;
        _custom = false;
      });
    }
  }

  /// 확인 창의 "○○ 등록하기". 바로 열었으면 닫으면서 문구를 돌려주고, 목록에서 왔으면 목록으로.
  Future<void> _submit() async {
    if (_busy || !_c.canAddHabit) return;
    final s = GameScope.read(context);
    final name = _c.draftName.text.trim();
    if (s.hasHabitNamed(name)) {
      _toast('이미 있는 습관이에요 · $name'); // 같은 습관 중복 등록 막기 (11-26, 서버 모드도 보내기 전에)
      return;
    }
    setState(() => _busy = true);
    final h = await runGameAction(
      context,
      (r) => r.addHabit(
        name: name,
        categoryId: _c.draftCategory!,
        measureIndex: _c.draftMeasure,
        target: _c.draftNeedsTarget ? _c.draftTarget : 1,
        periodIndex: _c.draftPeriod,
      ),
      onError: _toast,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (h == null) return;
    s.lastAddedHabitId = h.id;
    final msg = '$name 등록! ${s.checkedInToday ? '내일' : '오늘'}부터 챗봇이 물어봐요';
    // 루틴몬이 "같이 하자!!" 하며 잠깐 뛰고 나서 닫는다
    setState(() {
      _celebrate = name;
      _preset = null;
      _typed.clear();
    });
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (!mounted) return;
    setState(() => _celebrate = null);
    if (widget.startAdding) {
      Navigator.of(context).pop(msg);
    } else {
      setState(() => _adding = false);
      _toast(msg);
    }
  }

  /// ◀: 바로 열었거나 목록이면 닫기, 목록에서 온 새 습관 화면이면 목록으로.
  void _back() {
    if (_adding && !widget.startAdding) {
      setState(() => _adding = false);
    } else {
      Navigator.of(context).pop();
    }
  }

  void _openList() => setState(() => _adding = false);

  /// 새 습관 화면 장면의 루틴몬: 대화 상대 (없으면 첫 번째).
  static String? _partnerAsset(GameState s) {
    final m = s.monsterByUid(s.chatPartnerUid) ?? s.monsters.firstOrNull;
    return m == null ? null : Catalog.speciesById(m.speciesId).assetAt(m.level);
  }

  Future<void> _confirmRemove(GameState s, Habit h) async {
    if (!s.canRemoveHabit) {
      _toast('습관은 1개 이상 있어야 해요');
      return;
    }
    final ok = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '그만두기 취소',
      barrierColor: AppColors.black.withValues(alpha: 0),
      pageBuilder: (ctx, _, __) => _RemoveConfirm(habit: h),
    );
    if (ok != true || !mounted) return;
    final removed = await runGameAction(context, (r) => r.removeHabit(h), onError: _toast);
    if (removed == true) _toast('${h.name} 습관을 그만뒀어요');
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    _typed.dispose();
    _c.removeListener(_onChange);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = GameScope.of(context);
    final count = '${s.habits.length}/${Economy.maxActiveHabits}';
    final listCount = '${s.habits.length} / ${Economy.maxActiveHabits}';
    return Scaffold(
      backgroundColor: AppColors.night,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                _TopBar(
                  title: _adding ? '새 습관' : '내 습관',
                  badge: _adding ? '내 습관 $count ›' : listCount,
                  onBadgeTap: _adding ? _openList : null,
                  backLabel: _adding && !widget.startAdding ? '내 습관으로' : '닫기',
                  onBack: _back,
                ),
                Expanded(
                  child: _adding
                      ? _AddForm(
                          c: _c,
                          preset: _preset,
                          celebrate: _celebrate,
                          typed: _typed,
                          monsterAsset: _partnerAsset(s),
                          onCategory: _pickCategory,
                          onPreset: _pickPreset,
                          onCustom: _pickTyped,
                          onStart: _submit,
                        )
                      : _list(s),
                ),
              ],
            ),
            if (_toastText != null)
              Positioned(
                left: 0,
                right: 0,
                top: 70,
                child: IgnorePointer(child: Center(child: PixelToast(text: _toastText!))),
              ),
          ],
        ),
      ),
    );
  }

  // ---------- 목록 ----------
  /// 내 습관 (12-07, 시안 A): 새 습관 화면과 같은 모양 — 위에 필드 장면 · 루틴몬 말풍선, 아래 흰 판에 줄로 나눈 목록.
  Widget _list(GameState s) {
    final empty = Economy.maxActiveHabits - s.habits.length;
    const sceneH = 230.0;
    const panelTop = 206.0;
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: HomeScene(
            height: sceneH,
            monsterAsset: _partnerAsset(s),
            line: '지금 ${s.habits.length}개 하는 중!',
            lineSub: empty > 0 ? '$empty자리 더 넣을 수 있어' : '자리가 꽉 찼어',
            monsterX: 0.78,
            monsterHeight: 80,
            ground: 80,
            animate: TickerMode.valuesOf(context).enabled,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: panelTop,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            decoration: const BoxDecoration(
              color: AppColors.habitPanel,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.checkedInToday
                      ? '오늘 체크는 이미 끝났어요. 지금 추가한 습관은 내일부터 성실도에 반영돼요.'
                      : '매일 챗봇이 물어봐요 · 하루 성실도에는 점수가 높은 ${Economy.dailyHabitCap}개가 반영돼요',
                  style: const TextStyle(fontSize: 12.5, height: 1.5, color: AppColors.habitMuted),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(top: 4, bottom: 12),
                    children: [
                      for (final h in s.habits) _HabitRow(habit: h, onRemove: () => _confirmRemove(s, h)),
                      for (var i = 0; i < empty; i++) _EmptySlot(onTap: () => setState(_startAdd)),
                    ],
                  ),
                ),
                _bottom(s),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------- 아래 버튼 (흰 판 안의 금색 알약) ----------
  Widget _bottom(GameState s) {
    final can = s.canAddHabit;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      child: Semantics(
        button: true,
        enabled: can,
        excludeSemantics: true,
        label: can ? '새 습관 추가' : '습관이 꽉 찼어요',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: can ? () => setState(_startAdd) : null,
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: can ? AppColors.gold : AppColors.habitSoft,
              borderRadius: BorderRadius.circular(26),
              boxShadow: can ? const [BoxShadow(color: AppColors.goldShadow, offset: Offset(0, 4))] : null,
            ),
            child: Text(
              can ? '+ 새 습관 추가' : '습관이 꽉 찼어요 (${s.habits.length}/${Economy.maxActiveHabits})',
              style: TextStyle(
                  fontFamily: AppTheme.pixelFont,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: can ? AppColors.night : AppColors.habitMuted),
            ),
          ),
        ),
      ),
    );
  }
}

/// 위 막대: ◀ · 제목 · 개수(또는 단계).
class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.badge, required this.backLabel, required this.onBack, this.onBadgeTap});
  final String title;
  final String badge;
  final String backLabel;
  final VoidCallback onBack;

  /// 오른쪽 칩을 누르면 (새 습관 화면의 "내 습관 n/5 ›" → 목록).
  final VoidCallback? onBadgeTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
      decoration: const BoxDecoration(
        color: AppColors.nightDeep,
        border: Border(bottom: BorderSide(color: AppColors.nightLine, width: 3)),
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: backLabel,
            excludeSemantics: true,
            onTap: onBack,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onBack,
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.nightRaised,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.nightLine2, width: 3),
                ),
                child: const Text('◀', style: TextStyle(fontSize: 14, color: AppColors.text)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(title, style: const TextStyle(fontFamily: AppTheme.pixelFont, fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.text)),
          ),
          Semantics(
            button: onBadgeTap != null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onBadgeTap,
              child: Container(
                constraints: BoxConstraints(minHeight: onBadgeTap != null ? 40 : 0),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                // 알약 모양 (12-07 — 네모 칸이 딱딱해 보인다는 피드백)
                decoration: BoxDecoration(
                  color: AppColors.nightRaised,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.gold, width: 2),
                ),
                child: Text(badge, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.gold)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 목록의 습관 한 줄 (12-07, 시안 A): 새 습관 추천 줄과 같은 모양 — 분야 아이콘 · 이름 · 하루 목표 · 기간, 오른쪽 [그만두기] 알약.
class _HabitRow extends StatelessWidget {
  const _HabitRow({required this.habit, required this.onRemove});
  final Habit habit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final cat = Catalog.category(habit.categoryId);
    final m = cat.measures[habit.measureIndex];
    final meta = '${m.isOX ? '매일 했다 / 못 했다' : '하루 ${formatNum(habit.target)}${m.unit}'} · ${Catalog.periods[habit.periodIndex].$1} 도전';
    return Container(
      constraints: const BoxConstraints(minHeight: 68),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.habitLine, width: 2))),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: AppColors.habitSoft, shape: BoxShape.circle),
            child: CategoryIcon(habit.categoryId, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(habit.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
                const SizedBox(height: 3),
                Text(meta, style: const TextStyle(fontSize: 12.5, color: AppColors.habitMuted)),
              ],
            ),
          ),
          Semantics(
            container: true,
            button: true,
            label: '${habit.name} 그만두기',
            excludeSemantics: true,
            onTap: onRemove,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.habitSoft, borderRadius: BorderRadius.circular(18)),
                child: const Text('그만두기', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.habitMuted)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 아직 비어 있는 습관 자리: 점선 동그라미 · "빈 자리" · 오른쪽 + . 누르면 새 습관으로.
class _EmptySlot extends StatelessWidget {
  const _EmptySlot({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '빈 자리, 새 습관 추가',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 68,
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.habitLine, width: 2))),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.sheetCheckLine, width: 2),
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(child: Text('빈 자리', style: TextStyle(fontSize: 14, color: AppColors.lavender))),
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: AppColors.purpleDeep, shape: BoxShape.circle),
                child: const PixelIcon(layers: [PixelLayer(PixelIcons.plus, AppColors.white)], size: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- 추가 폼 ----------

/// 새 습관: 한 화면에 한 가지씩 묻는다 (무엇을 → 얼마나 → 언제까지).
/// 새 습관 화면: 분야 칩 + 추천 목록 + 직접 적기만. 누르면 [_DraftSheet] 확인 창에서 목표 · 기간을 보고 바로 등록
/// (기획 2026-11-26-습관-빠른-추가, 같은 날 "화면이 복잡함" 피드백으로 카드를 확인 창으로 옮김).
/// 새 습관 화면 (11-27 개편, 시안 B): 위에 필드 장면 — 루틴몬이 만화 말풍선으로 묻고, 그 아래 직접 적기 칸.
/// 장면 아래를 흰 판이 덮고, 분야 탭(밑줄) → 추천 목록(상자 없이 줄로 나눔).
/// 추천을 누르면 그 줄 아래로 하루 목표 · 기간이 펼쳐지고 [이걸로 시작하기]로 바로 등록한다.
class _AddForm extends StatelessWidget {
  const _AddForm({
    required this.c,
    required this.preset,
    required this.celebrate,
    required this.typed,
    required this.monsterAsset,
    required this.onCategory,
    required this.onPreset,
    required this.onCustom,
    required this.onStart,
  });
  final OnboardingController c;

  /// 펼친 추천 번호 (없으면 null).
  final int? preset;

  /// 방금 등록한 습관 이름 — 루틴몬이 기뻐하는 중 (닫히기 직전).
  final String? celebrate;

  /// 직접 적기 칸.
  final TextEditingController typed;
  final String? monsterAsset;
  final void Function(String id) onCategory;
  final void Function(int i, (String, int, double) p) onPreset;
  final VoidCallback onCustom;
  final VoidCallback onStart;

  static const double _sceneH = 250;
  static const double _panelTop = 226;

  (String, String?) _say() {
    if (celebrate != null) return ('좋아! $celebrate 같이 하자!!', null);
    if (preset != null) {
      final name = c.draftName.text.trim();
      return c.draftNeedsTarget ? ('$name! 하루에 얼마나 할래?', null) : ('$name! 매일 했는지 물어볼게', null);
    }
    return ('어떤 습관 해 볼까?', '골라 주면 내가 매일 물어볼게');
  }

  @override
  Widget build(BuildContext context) {
    final s = GameScope.of(context);
    final cat = c.draftCat;
    final presets = cat == null ? const <(String, int, double)>[] : (Catalog.habitPresets[cat.id] ?? const []);
    final canMake = typed.text.trim().isNotEmpty;
    final (line, sub) = _say();
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: HomeScene(
            height: _sceneH,
            monsterAsset: monsterAsset,
            line: line,
            lineSub: sub,
            monsterX: 0.72,
            monsterHeight: 80,
            ground: 96,
            excited: celebrate != null,
            animate: TickerMode.valuesOf(context).enabled,
          ),
        ),
        // 직접 적기: 장면 아래쪽에 흰 알약 입력칸 + 금색 [만들기]
        Positioned(
          left: 16,
          right: 16,
          top: _sceneH - 44 - 48,
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.purpleDeep, width: 3),
                  ),
                  child: Semantics(
                    label: '습관 이름 직접 적기',
                    child: TextField(
                      controller: typed,
                      cursorColor: AppColors.purple,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.purpleDeep),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                        hintText: '직접 적기 — 예: 저녁 산책',
                        hintStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.habitMuted),
                      ),
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => onCustom(),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                enabled: canMake,
                label: '만들기',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: canMake ? onCustom : null,
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: canMake ? AppColors.gold : AppColors.habitPanel,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppColors.purpleDeep, width: 3),
                    ),
                    child: Text('만들기',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700, color: canMake ? AppColors.night : AppColors.habitMuted)),
                  ),
                ),
              ),
            ],
          ),
        ),
        // 흰 판: 분야 탭 → 추천 목록
        Positioned(
          left: 0,
          right: 0,
          top: _panelTop,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            decoration: const BoxDecoration(
              color: AppColors.habitPanel,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.habitLine, width: 2))),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final id in c.picked) ...[
                          _CategoryTab(id: id, selected: c.draftCategory == id, onTap: () => onCategory(id)),
                          const SizedBox(width: 20),
                        ],
                      ],
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 12, bottom: 2),
                  child: Text('눌러서 하루 목표 · 기간을 정해요', style: TextStyle(fontSize: 12.5, color: AppColors.habitMuted)),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 20),
                    children: [
                      if (cat != null)
                        for (var i = 0; i < presets.length; i++)
                          Container(
                            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.habitLine))),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _PresetRow(
                                  categoryId: cat.id,
                                  name: presets[i].$1,
                                  meta: preset == i
                                      ? (c.draftNeedsTarget ? '하루 ${formatNum(c.draftTarget)}${c.draftMeasureInfo!.unit}' : '매일 했다 / 못 했다')
                                      : cat.measures[presets[i].$2].isOX
                                          ? '매일 했다 / 못 했다'
                                          : '하루 ${formatNum(presets[i].$3)}${cat.measures[presets[i].$2].unit}',
                                  exists: s.hasHabitNamed(presets[i].$1),
                                  open: preset == i,
                                  onTap: () => onPreset(i, presets[i]),
                                ),
                                if (preset == i) _PresetDetail(c: c, onStart: onStart),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 펼친 추천: 하루 목표(− 큰 숫자 +) · 기간 알약 · 재는 방법 · [이걸로 시작하기].
class _PresetDetail extends StatelessWidget {
  const _PresetDetail({required this.c, required this.onStart});
  final OnboardingController c;
  final VoidCallback onStart;

  static Widget _label(String t) =>
      SizedBox(width: 36, child: Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.habitMuted)));

  @override
  Widget build(BuildContext context) {
    final m = c.draftMeasureInfo!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(52, 2, 0, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (c.draftNeedsTarget) ...[
            Row(
              children: [
                _label('하루'),
                _StepButton(label: '−', semanticLabel: '목표 줄이기', onTap: c.decTarget),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: formatNum(c.draftTarget)),
                      TextSpan(
                          text: ' ${m.unit}',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.habitMuted)),
                    ]),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontFamily: AppTheme.pixelFont, fontSize: 30, fontWeight: FontWeight.w700, color: AppColors.purple),
                  ),
                ),
                _StepButton(label: '+', semanticLabel: '목표 늘리기', onTap: c.incTarget, filled: true),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              _label('기간'),
              for (var i = 0; i < Catalog.periods.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: _Choice(
                    selected: c.draftPeriod == i,
                    semanticLabel: '${Catalog.periods[i].$1} 도전',
                    onTap: () => c.pickPeriod(i),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                        Text(Catalog.periods[i].$1,
                            style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: c.draftPeriod == i ? AppColors.white : AppColors.purpleDeep)),
                        Text(' ${Catalog.periodMult(i)}',
                            style: TextStyle(fontSize: 10.5, color: c.draftPeriod == i ? AppColors.goldLight : AppColors.habitMuted)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text('재는 방법: ${m.isOX ? '${m.label} (했다/못 했다)' : '${m.label} (${m.unit})'} · 끝까지 지키면 보너스 ${Catalog.periodMult(c.draftPeriod)}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.habitMuted)),
          const SizedBox(height: 12),
          _StartButton(label: '이걸로 시작하기', onTap: c.canAddHabit ? onStart : null),
        ],
      ),
    );
  }
}

/// 금색 알약 버튼 (높이 50, 아래 그림자).
class _StartButton extends StatelessWidget {
  const _StartButton({required this.label, this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    return Semantics(
      button: true,
      enabled: on,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? AppColors.gold : AppColors.habitSoft,
            borderRadius: BorderRadius.circular(25),
            boxShadow: on ? const [BoxShadow(color: AppColors.goldShadow, offset: Offset(0, 3))] : null,
          ),
          child: Text(label,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: on ? AppColors.night : AppColors.habitMuted)),
        ),
      ),
    );
  }
}

/// 추천 · 직접 적기를 누르면 아래에서 올라오는 작은 확인 창: 이름 → 하루 목표 → 기간 → [등록하기].
/// 재는 방법은 기본값이 맞는 경우가 많아 "자세히" 안에 숨긴다 (11-26 피드백 "화면이 복잡함").
class _DraftSheet extends StatefulWidget {
  const _DraftSheet({required this.c, required this.custom, required this.onSubmit, this.chooseCategory = false});
  final OnboardingController c;
  final bool custom;

  /// 직접 적은 습관: 분야를 창에서 보고 바꾼다 (11-27).
  final bool chooseCategory;
  final VoidCallback onSubmit;

  @override
  State<_DraftSheet> createState() => _DraftSheetState();
}

class _DraftSheetState extends State<_DraftSheet> {
  bool _more = false;

  static Widget _small(String text) => Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.habitMuted));

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.c,
      builder: (context, _) {
        final c = widget.c;
        final cat = c.draftCat!;
        final m = c.draftMeasureInfo!;
        final name = c.draftName.text.trim();
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            decoration: const BoxDecoration(
              color: AppColors.habitPanel,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: Container(width: 46, height: 5, decoration: BoxDecoration(color: AppColors.habitLine, borderRadius: BorderRadius.circular(3)))),
                    const SizedBox(height: 14),
                    // 이름
                    Row(
                      children: [
                        CategoryIcon(cat.id, size: 28),
                        const SizedBox(width: 10),
                        Expanded(
                          child: widget.custom
                              ? Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  decoration: BoxDecoration(
                                    color: AppColors.white,
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(color: AppColors.purpleDeep, width: 3),
                                  ),
                                  child: Semantics(
                                    label: '습관 이름',
                                    child: TextField(
                                      controller: c.draftName,
                                      autofocus: true,
                                      cursorColor: AppColors.purple,
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.purpleDeep),
                                      decoration: const InputDecoration(
                                        border: InputBorder.none,
                                        isDense: true,
                                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                                        hintText: '습관 이름 (예: 저녁 산책)',
                                        hintStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.habitMuted),
                                      ),
                                      textInputAction: TextInputAction.done,
                                    ),
                                  ),
                                )
                              : Text(name,
                                  style: const TextStyle(
                                      fontFamily: AppTheme.pixelFont, fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    // 분야: 직접 적은 습관은 어느 분야인지 여기서 보고 바꾼다 (11-27 — 처음엔 판에서 고른 분야)
                    if (widget.chooseCategory) ...[
                      Row(
                        children: [
                          SizedBox(width: 64, child: _small('분야')),
                          for (var i = 0; i < c.picked.length; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            Expanded(
                              child: _Choice(
                                selected: c.draftCategory == c.picked[i],
                                semanticLabel: '분야 ${Catalog.category(c.picked[i]).name}',
                                onTap: () => c.pickDraftCategory(c.picked[i]),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CategoryIcon(c.picked[i], size: 14, outline: 0),
                                      const SizedBox(width: 4),
                                      Text(Catalog.category(c.picked[i]).short,
                                          style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: c.draftCategory == c.picked[i] ? AppColors.white : AppColors.purpleDeep)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                    // 하루 목표
                    if (c.draftNeedsTarget)
                      Row(
                        children: [
                          SizedBox(width: 64, child: _small('하루 목표')),
                          _StepButton(label: '−', semanticLabel: '목표 줄이기', onTap: c.decTarget),
                          Expanded(
                            child: Text.rich(
                              TextSpan(children: [
                                TextSpan(text: formatNum(c.draftTarget)),
                                TextSpan(
                                    text: ' ${m.unit}',
                                    style: const TextStyle(
                                        fontFamily: AppTheme.bodyFont,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w400,
                                        color: AppColors.habitMuted)),
                              ]),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontFamily: AppTheme.pixelFont, fontSize: 28, fontWeight: FontWeight.w700, color: AppColors.purple),
                            ),
                          ),
                          _StepButton(label: '+', semanticLabel: '목표 늘리기', onTap: c.incTarget, filled: true),
                        ],
                      )
                    else
                      const Text('매일 챗봇이 "오늘 했어?"라고 물어봐요.',
                          style: TextStyle(fontSize: 13, height: 1.6, color: AppColors.purpleDeep)),
                    const SizedBox(height: 16),
                    // 기간
                    Row(
                      children: [
                        SizedBox(width: 64, child: _small('기간')),
                        for (var i = 0; i < Catalog.periods.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          Expanded(
                            child: _Choice(
                              selected: c.draftPeriod == i,
                              semanticLabel: '${Catalog.periods[i].$1} 도전',
                              onTap: () => c.pickPeriod(i),
                              child: Center(
                                child: Text(Catalog.periods[i].$1,
                                    style: TextStyle(
                                        fontFamily: AppTheme.pixelFont,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: c.draftPeriod == i ? AppColors.white : AppColors.purpleDeep)),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(left: 64),
                      child: Text('끝까지 지키면 보너스 ${Catalog.periodMult(c.draftPeriod)}',
                          style: const TextStyle(fontSize: 11, color: AppColors.habitMuted)),
                    ),
                    const SizedBox(height: 10),
                    // 자세히: 재는 방법
                    Semantics(
                      button: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _more = !_more),
                        child: SizedBox(
                          height: 40,
                          child: Row(
                            children: [
                              Text(_more ? '자세히 ▲' : '자세히 ▼',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.purple)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text('재는 방법: ${m.isOX ? '${m.label} (했다/못 했다)' : '${m.label} (${m.unit})'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5, color: AppColors.habitMuted)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_more) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (var i = 0; i < cat.measures.length; i++)
                            _MeasureChip(
                              label: cat.measures[i].isOX
                                  ? '${cat.measures[i].label} (했다/못 했다)'
                                  : '${cat.measures[i].label} (${cat.measures[i].unit})',
                              selected: c.draftMeasure == i,
                              onTap: () => c.pickMeasure(i),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 6),
                    _StartButton(
                      label: c.canAddHabit ? '$name 등록하기' : '습관 이름을 적어 주세요',
                      onTap: c.canAddHabit ? widget.onSubmit : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 재는 방법 칩 (작게, 고르면 보라색).
class _MeasureChip extends StatelessWidget {
  const _MeasureChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.purpleDeep : AppColors.habitSoft,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: selected ? AppColors.white : AppColors.purpleDeep)),
        ),
      ),
    );
  }
}

/// 고르는 알약 (흰 판 위, 11-27): 고르면 남색으로 채워진다.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.selected,
    required this.onTap,
    required this.child,
    this.semanticLabel,
  });
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: double.infinity,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.purpleDeep : AppColors.habitSoft,
            borderRadius: BorderRadius.circular(22),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// 하루 목표 − / + 동그라미 버튼 (11-27). [filled]면 보라로 채운다 (+).
class _StepButton extends StatelessWidget {
  const _StepButton({required this.label, required this.semanticLabel, required this.onTap, this.filled = false});
  final String label;
  final String semanticLabel;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: filled ? AppColors.purple : AppColors.white,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.purpleDeep, width: 2.5),
          ),
          child: Text(label,
              style: TextStyle(fontSize: 22, height: 1, fontWeight: FontWeight.w700, color: filled ? AppColors.white : AppColors.purpleDeep)),
        ),
      ),
    );
  }
}

class _RemoveConfirm extends StatelessWidget {
  const _RemoveConfirm({required this.habit});
  final Habit habit;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        onTap: () => Navigator.of(context).pop(false),
        child: PopupCard(
          title: '습관 그만두기',
          ribbonColor: AppColors.redSoft,
          ribbonText: AppColors.white,
          maxWidth: 300,
          children: [
            GestureDetector(
              onTap: () {}, // 카드 안을 눌러도 닫히지 않게
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text("'${habit.name}' 습관을 그만둘까요?",
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.brownText)),
                  const SizedBox(height: 6),
                  const Text('지금까지 받은 골드와 몬스터는 그대로예요. 그만둔 습관은 되돌릴 수 없어요.',
                      style: TextStyle(fontSize: 11, height: 1.6, color: AppColors.brownMuted)),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: PixelButton(
                          label: '취소',
                          onPressed: () => Navigator.of(context).pop(false),
                          color: AppColors.parchment,
                          shadowColor: AppColors.parchmentShadow,
                          textColor: AppColors.brownText,
                          height: 42,
                          depth: 4,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: PixelButton(
                          label: '그만두기',
                          semanticLabel: '그만두기 확인',
                          onPressed: () => Navigator.of(context).pop(true),
                          color: AppColors.redSoft,
                          shadowColor: AppColors.redShadow,
                          textColor: AppColors.white,
                          height: 42,
                          depth: 4,
                          fontSize: 12,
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
    );
  }
}

/// 분야 탭 (11-27): 상자 없이 아이콘 + 이름, 고르면 아래 보라 밑줄.
class _CategoryTab extends StatelessWidget {
  const _CategoryTab({required this.id, required this.selected, required this.onTap});
  final String id;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: Catalog.category(id).name,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: selected ? AppColors.purple : Colors.transparent, width: 4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Opacity(opacity: selected ? 1 : 0.55, child: CategoryIcon(id, size: 18, outline: 0)),
              const SizedBox(width: 6),
              Text(Catalog.category(id).short,
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: selected ? AppColors.purpleDeep : AppColors.habitMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 추천 한 줄 (11-27): 분야 아이콘 · 이름 · 하루 목표 · 오른쪽 알약 (+ / 닫기 / 등록됨). 상자 없이 줄로만 나눈다.
class _PresetRow extends StatelessWidget {
  const _PresetRow({
    required this.categoryId,
    required this.name,
    required this.meta,
    required this.exists,
    required this.open,
    required this.onTap,
  });
  final String categoryId;
  final String name;
  final String meta;
  final bool exists;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (String btn, Color bg, Color ink) = exists
        ? ('등록됨', AppColors.habitSoft, AppColors.habitMuted)
        : open
            ? ('닫기', AppColors.habitSoft, AppColors.purpleDeep)
            : ('+', AppColors.purpleDeep, AppColors.white);
    return Semantics(
      button: true,
      enabled: !exists,
      expanded: open,
      label: exists ? '$name, 이미 등록됨' : '$name, $meta',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: exists ? 0.6 : 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: AppColors.habitSoft, shape: BoxShape.circle),
                  child: CategoryIcon(categoryId, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
                      const SizedBox(height: 2),
                      Text(meta, style: const TextStyle(fontSize: 12.5, color: AppColors.habitMuted)),
                    ],
                  ),
                ),
                Container(
                  height: 32,
                  constraints: const BoxConstraints(minWidth: 32),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
                  child: btn == '+'
                      ? const PixelIcon(layers: [PixelLayer(PixelIcons.plus, AppColors.white)], size: 12)
                      : Text(btn, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
