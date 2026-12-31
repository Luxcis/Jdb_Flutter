import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class TofuItem {
  const TofuItem({
    required this.label,
    required this.icon,
    required this.route,
    this.color,
  });

  final String label;
  final IconData icon;
  final String route;

  /// 可选的固定图标色；为 null 时使用主题主色区分入口。
  final Color? color;
}

class TofuScroll extends StatelessWidget {
  const TofuScroll({super.key});

  static const items = [
    TofuItem(label: '看热播', icon: Icons.play_circle, route: '/rankings?tab=hot'),
    TofuItem(label: '随便看', icon: Icons.casino, route: '/lucky-movies'),
    TofuItem(label: 'AV资讯', icon: Icons.article, route: '/articles'),
    TofuItem(label: '看短评', icon: Icons.reviews, route: '/reviews'),
    TofuItem(label: '找磁链', icon: Icons.link, route: '/search/magnet'),
    TofuItem(label: '系列', icon: Icons.collections, route: '/series'),
    TofuItem(label: '片商', icon: Icons.business, route: '/makers'),
    TofuItem(label: '导演', icon: Icons.person, route: '/directors'),
  ];

  @override
  Widget build(BuildContext context) {
    // 主题必须在自身 build 中解析（依赖随之注册）。若只放在下方 itemBuilder
    // 闭包内，元素被框架复用（deactivate→activate）后依赖不会重建，
    // 豆腐块将不再实时跟随深浅色切换。
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textStyle = theme.textTheme.labelMedium?.copyWith(
      color: colorScheme.onSurface,
    );
    return SizedBox(
      height: 88,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final item = items[i];
          return SizedBox.square(
            dimension: 72,
            child: Card(
              key: Key('tofu-${item.label}'),
              margin: EdgeInsets.zero,
              color: colorScheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  if (item.route == '/rankings?tab=hot') {
                    context.go(item.route);
                    return;
                  }
                  context.push(item.route);
                },
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 4,
                  children: [
                    Icon(
                      item.icon,
                      size: 22,
                      color: item.color ?? colorScheme.primary,
                    ),
                    Text(
                      item.label,
                      style: textStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
