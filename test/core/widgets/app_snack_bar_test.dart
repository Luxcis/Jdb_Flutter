import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/widgets/app_snack_bar.dart';

void main() {
  testWidgets('普通页面上下文经 ScaffoldMessenger 展示', (tester) async {
    BuildContext? pageContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              pageContext = context;
              return const SizedBox();
            },
          ),
        ),
      ),
    );

    AppSnackBar.show(pageContext!, const SnackBar(content: Text('页面提示')));
    await tester.pump();

    expect(find.text('页面提示'), findsOneWidget);
    expect(find.byKey(AppSnackBar.overlayKey), findsNothing);

    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('页面提示'), findsNothing);
  });

  testWidgets('底部面板内触发提示显示在面板之上且不误触遮罩', (tester) async {
    BuildContext? sheetContext;
    var actionPressed = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                key: const Key('open-sheet'),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (context) {
                    sheetContext = context;
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('面板内容'),
                    );
                  },
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();
    expect(find.text('面板内容'), findsOneWidget);

    AppSnackBar.show(
      sheetContext!,
      SnackBar(
        content: const Text('面板内提示'),
        action: SnackBarAction(label: '动作', onPressed: () => actionPressed++),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('面板内提示'), findsOneWidget);
    expect(find.byKey(AppSnackBar.overlayKey), findsOneWidget);

    // 点击提示文字不会穿透到遮罩关闭底部面板。
    await tester.tap(find.text('面板内提示'));
    await tester.pumpAndSettle();
    expect(find.text('面板内容'), findsOneWidget);
    expect(find.text('面板内提示'), findsOneWidget);

    await tester.tap(find.text('动作'));
    await tester.pumpAndSettle();
    expect(actionPressed, 1);
    expect(find.text('面板内提示'), findsNothing);
    expect(find.text('面板内容'), findsOneWidget);
  });

  testWidgets('对话框内触发提示显示在对话框之上且不关闭弹窗', (tester) async {
    BuildContext? dialogContext;
    var actionPressed = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                key: const Key('open-dialog'),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) {
                    dialogContext = context;
                    return const AlertDialog(content: Text('对话框内容'));
                  },
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open-dialog')));
    await tester.pumpAndSettle();
    expect(find.text('对话框内容'), findsOneWidget);

    AppSnackBar.show(
      dialogContext!,
      SnackBar(
        content: const Text('对话框内提示'),
        action: SnackBarAction(label: '动作', onPressed: () => actionPressed++),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('对话框内提示'), findsOneWidget);
    expect(find.byKey(AppSnackBar.overlayKey), findsOneWidget);

    await tester.tap(find.text('对话框内提示'));
    await tester.pumpAndSettle();
    expect(find.text('对话框内容'), findsOneWidget);

    await tester.tap(find.text('动作'));
    await tester.pumpAndSettle();
    expect(actionPressed, 1);
    expect(find.text('对话框内提示'), findsNothing);
    expect(find.text('对话框内容'), findsOneWidget);
  });

  testWidgets('面板打开期间页面上下文触发提示同样显示在面板之上', (tester) async {
    BuildContext? pageContext;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              pageContext = context;
              return Center(
                child: FilledButton(
                  key: const Key('open-sheet'),
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    builder: (_) => const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('面板'),
                    ),
                  ),
                  child: const Text('打开'),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();

    AppSnackBar.show(pageContext!, const SnackBar(content: Text('页面侧提示')));
    await tester.pumpAndSettle();

    expect(find.text('页面侧提示'), findsOneWidget);
    expect(find.byKey(AppSnackBar.overlayKey), findsOneWidget);
    expect(find.text('面板'), findsOneWidget);
  });

  testWidgets('覆层提示默认约 4 秒后自动收起', (tester) async {
    BuildContext? sheetContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                key: const Key('open-sheet'),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (context) {
                    sheetContext = context;
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('面板'),
                    );
                  },
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();

    AppSnackBar.show(sheetContext!, const SnackBar(content: Text('自动收起')));
    await tester.pumpAndSettle();
    expect(find.text('自动收起'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('自动收起'), findsNothing);
  });

  testWidgets('带 action 的覆层提示持久显示，点击 action 执行并收起', (tester) async {
    BuildContext? sheetContext;
    var pressed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                key: const Key('open-sheet'),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (context) {
                    sheetContext = context;
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('面板'),
                    );
                  },
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();

    AppSnackBar.show(
      sheetContext!,
      SnackBar(
        content: const Text('持久提示'),
        action: SnackBarAction(label: '去配置', onPressed: () => pressed++),
      ),
    );
    await tester.pumpAndSettle();

    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('持久提示'), findsOneWidget);

    await tester.tap(find.text('去配置'));
    await tester.pumpAndSettle();
    expect(pressed, 1);
    expect(find.text('持久提示'), findsNothing);
  });

  testWidgets('hideCurrent 可立即隐藏覆层提示', (tester) async {
    BuildContext? sheetContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                key: const Key('open-sheet'),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (context) {
                    sheetContext = context;
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('面板'),
                    );
                  },
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();

    AppSnackBar.show(sheetContext!, const SnackBar(content: Text('可隐藏')));
    await tester.pumpAndSettle();
    expect(find.text('可隐藏'), findsOneWidget);

    AppSnackBar.hideCurrent(sheetContext!);
    await tester.pumpAndSettle();
    expect(find.text('可隐藏'), findsNothing);
  });

  testWidgets('键盘弹出时覆层提示位于键盘上方', (tester) async {
    BuildContext? sheetContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                key: const Key('open-sheet'),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (context) {
                    sheetContext = context;
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('面板'),
                    );
                  },
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();

    AppSnackBar.show(sheetContext!, const SnackBar(content: Text('键盘上方')));
    await tester.pumpAndSettle();

    final bottom = tester.getBottomLeft(find.text('键盘上方')).dy;
    expect(bottom, lessThanOrEqualTo(600 + 1));
  });

  testWidgets('覆层与普通 SnackBar 互斥', (tester) async {
    BuildContext? pageContext;
    BuildContext? sheetContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              pageContext = context;
              return Center(
                child: FilledButton(
                  key: const Key('open-sheet'),
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    builder: (context) {
                      sheetContext = context;
                      return const Padding(
                        padding: EdgeInsets.all(32),
                        child: Text('面板'),
                      );
                    },
                  ),
                  child: const Text('打开'),
                ),
              );
            },
          ),
        ),
      ),
    );

    // 先展示普通 SnackBar，再在面板内展示覆层提示。
    AppSnackBar.show(pageContext!, const SnackBar(content: Text('普通提示')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();
    AppSnackBar.show(sheetContext!, const SnackBar(content: Text('覆层提示')));
    await tester.pumpAndSettle();
    expect(find.text('普通提示'), findsNothing);
    expect(find.text('覆层提示'), findsOneWidget);

    // 关闭面板后从页面展示普通 SnackBar，隐藏覆层提示。
    Navigator.of(sheetContext!).pop();
    await tester.pumpAndSettle();
    AppSnackBar.show(pageContext!, const SnackBar(content: Text('再次普通')));
    await tester.pumpAndSettle();
    expect(find.text('覆层提示'), findsNothing);
    expect(find.text('再次普通'), findsOneWidget);
  });

  testWidgets('连续展示覆层提示替换旧提示且保持在最顶层', (tester) async {
    BuildContext? sheetContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                key: const Key('open-sheet'),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (context) {
                    sheetContext = context;
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('面板'),
                    );
                  },
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();

    AppSnackBar.show(sheetContext!, const SnackBar(content: Text('第一条')));
    await tester.pumpAndSettle();
    expect(find.text('第一条'), findsOneWidget);

    AppSnackBar.show(sheetContext!, const SnackBar(content: Text('第二条')));
    await tester.pumpAndSettle();
    expect(find.text('第一条'), findsNothing);
    expect(find.text('第二条'), findsOneWidget);
    expect(find.byKey(AppSnackBar.overlayKey), findsOneWidget);
    expect(find.text('面板'), findsOneWidget);
  });

  testWidgets('关闭面板后立即展示提示仍可见', (tester) async {
    BuildContext? pageContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              pageContext = context;
              return Center(
                child: FilledButton(
                  key: const Key('open-sheet'),
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    builder: (sheetContext) => Center(
                      child: TextButton(
                        key: const Key('pick'),
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          AppSnackBar.show(
                            pageContext!,
                            const SnackBar(content: Text('已切换')),
                          );
                        },
                        child: const Text('选择'),
                      ),
                    ),
                  ),
                  child: const Text('打开'),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已切换'), findsOneWidget);
  });
}
