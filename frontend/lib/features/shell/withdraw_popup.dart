import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../core/widgets/popup_card.dart';
import '../auth/auth_gate.dart';
import '../auth/login_parts.dart' show PixelCheckbox;

/// 회원 탈퇴 확인 창 (기획 2026-12-29-회원-탈퇴). 설정 창의 "회원 탈퇴"로 연다.
/// 사라지는 것을 읽고 체크해야 누를 수 있고, 처리 중에는 닫히지 않는다.
class WithdrawPopup extends StatefulWidget {
  const WithdrawPopup({super.key});

  static Future<void> show(BuildContext context) => showGeneralDialog<void>(
        context: context,
        barrierDismissible: false,
        barrierColor: AppColors.black.withValues(alpha: 0),
        pageBuilder: (_, __, ___) => const WithdrawPopup(),
      );

  @override
  State<WithdrawPopup> createState() => _WithdrawPopupState();
}

class _WithdrawPopupState extends State<WithdrawPopup> {
  bool _agreed = false;
  bool _busy = false;
  String? _error;

  Future<void> _withdraw() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    String? error;
    WithdrawResult? result;
    try {
      result = await AuthScope.maybeRead(context)?.withdraw();
    } on AuthException catch (e) {
      error = e.message;
    } catch (_) {
      error = '탈퇴하지 못했어요. 잠시 후 다시 시도해 주세요';
    }
    if (!mounted) return;
    if (result == null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    final notice = switch (result) {
      WithdrawResult.done => '탈퇴가 끝났어요. 그동안 고마웠어요',
      WithdrawResult.loginLost => '로그인이 풀렸어요.\n탈퇴가 됐는지 다시 로그인해서 확인해 주세요',
    };
    nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => AuthGate(notice: notice)), (_) => false);
  }

  void _close() {
    if (!_busy) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(fontSize: 12, height: 1.7, color: AppColors.brownText);
    return PopScope(
      canPop: !_busy,
      child: Material(
        type: MaterialType.transparency,
        child: GestureDetector(
          onTap: _close,
          child: PopupCard(
            title: '회원 탈퇴',
            ribbonColor: AppColors.redSoft,
            ribbonText: AppColors.white,
            maxWidth: 300,
            children: [
              GestureDetector(
                onTap: () {}, // 카드 안을 눌러도 닫히지 않게
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('탈퇴하면 되돌릴 수 없어요',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.brownText)),
                        const SizedBox(height: 10),
                        const Text('· 루틴몬 · 골드 · 아이템이 사라져요\n· 습관 · 목표 · 대화가 사라져요\n· 다시 가입하면 처음부터 시작해요', style: body),
                        const SizedBox(height: 6),
                        const Text('체크인 횟수 · 골드 내역 같은 숫자 기록은 이메일과 이름을 지운 채로 남아요',
                            style: TextStyle(fontSize: 11, height: 1.6, color: AppColors.brownMuted)),
                        const SizedBox(height: 6),
                        PixelCheckbox(
                          label: '모두 사라지는 걸 확인했어요',
                          value: _agreed,
                          onLight: true,
                          minHeight: 48,
                          onChanged: (v) {
                            if (!_busy) setState(() => _agreed = v);
                          },
                        ),
                        if (_error != null) ...[
                          Semantics(
                            liveRegion: true,
                            child: Text(_error!,
                                style: const TextStyle(
                                    fontSize: 12, height: 1.5, fontWeight: FontWeight.w700, color: AppColors.redShadow)),
                          ),
                          const SizedBox(height: 8),
                        ],
                        PixelButton(
                          label: _busy ? '탈퇴하는 중…' : '탈퇴하기',
                          onPressed: _agreed && !_busy ? _withdraw : null,
                          color: AppColors.redSoft,
                          shadowColor: AppColors.redShadow,
                          textColor: AppColors.white,
                          height: 48,
                          depth: 4,
                          fontSize: 13,
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                          onPressed: _busy ? null : _close,
                          child: Text('취소',
                              style: TextStyle(
                                  fontSize: 13, color: AppColors.brownMuted.withValues(alpha: _busy ? 0.4 : 1))),
                        ),
                      ],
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
