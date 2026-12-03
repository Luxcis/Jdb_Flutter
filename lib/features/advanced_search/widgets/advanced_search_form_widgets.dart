import 'package:flutter/material.dart';

/// 表单分区：浅色小标题 + 内容。
class AdvancedSearchSection extends StatelessWidget {
  const AdvancedSearchSection({
    super.key,
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: child,
        ),
      ],
    );
  }
}

/// 「标签 + 值 + 右箭头」的可点击行。
class AdvancedSearchValueRow extends StatelessWidget {
  const AdvancedSearchValueRow({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.active = false,
    this.secondaryLabel,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  /// 是否已设置条件；已设置时值用主色显示。
  final bool active;
  final String? secondaryLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          // 条件名贴左、条件值（含箭头）贴右，两端与底部对齐。
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(label, style: theme.textTheme.bodyLarge),
                if (secondaryLabel case final secondary?) ...[
                  const SizedBox(width: 6),
                  Text(
                    secondary,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: active
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Icon(
                Icons.chevron_right,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AdvancedSearchYearMonthSelection {
  const AdvancedSearchYearMonthSelection(this.value);

  /// null 表示「不限」。
  final DateTime? value;
}

/// 年月选择弹层；返回 null 表示取消，[value] 为 null 表示清除。
Future<AdvancedSearchYearMonthSelection?> showAdvancedSearchYearMonthSheet(
  BuildContext context, {
  required String title,
  DateTime? initial,
}) {
  return showModalBottomSheet<AdvancedSearchYearMonthSelection>(
    context: context,
    showDragHandle: true,
    builder: (context) => _YearMonthSheet(title: title, initial: initial),
  );
}

class _YearMonthSheet extends StatefulWidget {
  const _YearMonthSheet({required this.title, this.initial});

  final String title;
  final DateTime? initial;

  @override
  State<_YearMonthSheet> createState() => _YearMonthSheetState();
}

class _YearMonthSheetState extends State<_YearMonthSheet> {
  static final List<int> _years = List<int>.generate(
    DateTime.now().year + 2 - 1970,
    (index) => 1970 + index,
  );

  late int _year;
  late int _month;
  late final FixedExtentScrollController _yearController;
  late final FixedExtentScrollController _monthController;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial ?? DateTime.now();
    _year = _years.contains(initial.year) ? initial.year : _years.last;
    _month = initial.month;
    _yearController = FixedExtentScrollController(
      initialItem: _years.indexOf(_year),
    );
    _monthController = FixedExtentScrollController(initialItem: _month - 1);
  }

  @override
  void dispose() {
    _yearController.dispose();
    _monthController.dispose();
    super.dispose();
  }

  void _confirm() {
    Navigator.of(
      context,
    ).pop(AdvancedSearchYearMonthSelection(DateTime(_year, _month)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(widget.title, style: theme.textTheme.titleMedium),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).pop(const AdvancedSearchYearMonthSelection(null)),
                  child: const Text('不限'),
                ),
              ],
            ),
            SizedBox(
              height: 180,
              child: Row(
                children: [
                  Expanded(
                    child: ListWheelScrollView.useDelegate(
                      controller: _yearController,
                      itemExtent: 40,
                      physics: const FixedExtentScrollPhysics(),
                      onSelectedItemChanged: (index) =>
                          setState(() => _year = _years[index]),
                      childDelegate: ListWheelChildBuilderDelegate(
                        builder: (context, index) => Center(
                          child: Text(
                            '${_years[index]}',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        childCount: _years.length,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListWheelScrollView.useDelegate(
                      controller: _monthController,
                      itemExtent: 40,
                      physics: const FixedExtentScrollPhysics(),
                      onSelectedItemChanged: (index) =>
                          setState(() => _month = index + 1),
                      childDelegate: ListWheelChildBuilderDelegate(
                        builder: (context, index) => Center(
                          child: Text(
                            '${(index + 1).toString().padLeft(2, '0')} 月',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        childCount: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _confirm, child: const Text('确定')),
            ),
          ],
        ),
      ),
    );
  }
}

class AdvancedSearchScoreSelection {
  const AdvancedSearchScoreSelection(this.value);

  /// null 表示「不限」。
  final double? value;
}

/// 评分选择弹层；返回 null 表示取消，[value] 为 null 表示清除。
Future<AdvancedSearchScoreSelection?> showAdvancedSearchScoreSheet(
  BuildContext context, {
  required String title,
  double? initial,
}) {
  return showModalBottomSheet<AdvancedSearchScoreSelection>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _ScoreSheet(title: title, initial: initial),
  );
}

class _ScoreSheet extends StatelessWidget {
  const _ScoreSheet({required this.title, this.initial});

  final String title;
  final double? initial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final values = [for (var index = 10; index >= 0; index--) index / 2];
    return SafeArea(
      child: SizedBox(
        height: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(title, style: theme.textTheme.titleMedium),
            ),
            Expanded(
              child: ListView(
                children: [
                  ListTile(
                    title: const Text('不限'),
                    trailing: initial == null ? const Icon(Icons.check) : null,
                    onTap: () => Navigator.of(
                      context,
                    ).pop(const AdvancedSearchScoreSelection(null)),
                  ),
                  for (final value in values)
                    ListTile(
                      title: Text(value.toStringAsFixed(1)),
                      trailing: initial == value
                          ? const Icon(Icons.check)
                          : null,
                      onTap: () => Navigator.of(
                        context,
                      ).pop(AdvancedSearchScoreSelection(value)),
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
