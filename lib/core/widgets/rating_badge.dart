import 'package:flutter/material.dart';

/// 榜单名次角标。
///
/// 使用盾形资源区分名次：前三名为金/银/铜色，第 4 名及以后为灰色；
/// 名次数字以白色粗体叠加，读屏朗读“第 N 名”而不是孤立的数字。
class RatingBadge extends StatelessWidget {
  const RatingBadge({super.key, required this.rank});

  final int rank;

  /// 按名次选择盾形资源：1 金、2 银、3 铜、其余灰色。
  static String assetForRank(int rank) {
    switch (rank) {
      case 1:
        return 'assets/images/ranking_1.png';
      case 2:
        return 'assets/images/ranking_2.png';
      case 3:
        return 'assets/images/ranking_3.png';
      default:
        return 'assets/images/ranking_4.png';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '第 $rank 名',
      // 只朗读一次“第 N 名”，不再额外朗读数字本身。
      excludeSemantics: true,
      child: Container(
        // 最小尺寸保持既有视觉；三位数名次由水平内边距撑开，文字单行不换行。
        constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Image.asset(
                assetForRank(rank),
                fit: BoxFit.fill,
                excludeFromSemantics: true,
              ),
            ),
            Padding(
              // 盾形底部有尖角，文字略向上偏移保持视觉居中。
              padding: const EdgeInsets.only(
                left: 4,
                right: 4,
                top: 1,
                bottom: 3,
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  '$rank',
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    shadows: [
                      Shadow(
                        color: Color(0x55000000),
                        offset: Offset(0, 1),
                        blurRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
