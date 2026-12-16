import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../core/widgets/popup_card.dart';
import '../../data/models.dart';
import 'quest_tab.dart';

/// 깜짝 퀘스트 팝업: 무슨 퀘스트인지 + [○○ 가기 ▶](큰 버튼) / [나중에](작은 글자).
/// `true`면 가기, `false`(나중에 · 바깥)면 퀘스트 탭에 남겨 둔다.
Future<bool> showSurprisePopup(BuildContext context, Quest q, {String? monsterAsset}) async {
  final go = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '닫기',
    barrierColor: AppColors.black.withValues(alpha: 0.55),
    pageBuilder: (ctx, _, __) => SurprisePopup(quest: q, monsterAsset: monsterAsset),
  );
  return go == true;
}

class SurprisePopup extends StatelessWidget {
  const SurprisePopup({super.key, required this.quest, this.monsterAsset});
  final Quest quest;

  /// 대상 몬스터가 있는 조건 깜짝이면 그 그림.
  final String? monsterAsset;

  @override
  Widget build(BuildContext context) {
    final q = quest;
    return Material(
      type: MaterialType.transparency,
      child: PopupCard(
        title: '깜짝 퀘스트',
        ribbonColor: AppColors.red,
        ribbonText: AppColors.white,
        maxWidth: 300,
        children: [
          if (monsterAsset != null) ...[
            Center(child: PixelImage(monsterAsset!, height: 64)),
            const SizedBox(height: 8),
          ],
          Text(q.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontFamily: AppTheme.pixelFont, fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.brownText)),
          const SizedBox(height: 8),
          Text(
            questHint(q) ?? (q.target > 1 ? '오늘 ${q.target}번 해 보세요' : '오늘 한 번 해 보세요'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, height: 1.6, color: AppColors.brownText),
          ),
          const SizedBox(height: 10),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.butter,
                border: Border.all(color: AppColors.inkBrown, width: 2),
              ),
              child: Text('보상 ${q.rewardGold}G',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.brownText)),
            ),
          ),
          const SizedBox(height: 16),
          PixelButton(
            label: questGoLabel(q),
            onPressed: () => Navigator.of(context).pop(true),
            color: AppColors.yellowButton,
            shadowColor: AppColors.yellowShadow,
            textColor: AppColors.brownText,
            borderColor: AppColors.inkBrown,
          ),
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
