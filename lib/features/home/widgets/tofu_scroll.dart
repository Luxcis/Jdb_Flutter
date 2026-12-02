import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class TofuItem {
  const TofuItem({
    required this.label,
    required this.icon,
    required this.route,
    required this.color,
  });

  final String label;
  final IconData icon;
  final String route;
  final Color color;
}

class TofuScroll extends StatelessWidget {
  const TofuScroll({super.key});

  static const items = [
    TofuItem(
      label: '看热播',
      icon: Icons.play_circle,
      route: '/rankings?tab=hot',
      color: Colors.lightBlue,
    ),
    TofuItem(
      label: '随便看',
      icon: Icons.casino,
      route: '/lucky-movies',
      color: Colors.purpleAccent,
    ),
    TofuItem(
      label: 'AV资讯',
      icon: Icons.article,
      route: '/articles',
      color: Colors.pinkAccent,
    ),
    TofuItem(
      label: '看短评',
      icon: Icons.reviews,
      route: '/reviews',
      color: Colors.orangeAccent,
    ),
    TofuItem(
      label: '找磁链',
      icon: Icons.link,
      route: '/search/magnet',
      color: Colors.green,
    ),
    TofuItem(
      label: '系列',
      icon: Icons.collections,
      route: '/series',
      color: Colors.teal,
    ),
    TofuItem(
      label: '片商',
      icon: Icons.business,
      route: '/makers',
      color: Colors.deepOrangeAccent,
    ),
    TofuItem(
      label: '导演',
      icon: Icons.person,
      route: '/directors',
      color: Colors.blueGrey,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    // 主题必须在自身 build 中解析（依赖随之注册）。若只放在下方 itemBuilder
    // 闭包内，元素被框架复用（deactivate→activate）后依赖不会重建，
    // 豆腐块将不再实时跟随深浅色切换。
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textStyle = theme.textTheme.bodySmall;
    return SizedBox(
      height: 88,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(8),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final item = items[i];
          return SizedBox.square(
            dimension: 72,
            child: Card(
              key: Key('tofu-${item.label}'),
              margin: EdgeInsets.zero,
              elevation: 2,
              shadowColor: Colors.black.withValues(alpha: 0.16),
              color: colorScheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: colorScheme.outlineVariant),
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
                    Icon(item.icon, size: 24, color: item.color),
                    Text(item.label, style: textStyle),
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
