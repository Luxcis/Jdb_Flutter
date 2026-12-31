import 'package:flutter/material.dart';
import 'package:jade/core/utils/user_facing_error.dart';
import 'package:jade/core/widgets/empty_state.dart';
import 'package:jade/core/widgets/error_retry_widget.dart';
import 'package:jade/core/widgets/pagination_controller.dart';

class PaginatedListView<T> extends StatelessWidget {
  const PaginatedListView({
    super.key,
    required this.controller,
    required this.itemBuilder,
    required this.emptyMessage,
  });

  final PaginationController<T> controller;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      switch (controller.phase) {
        case PaginationPhase.initialError:
          return ErrorRetryWidget(
            message: userFacingErrorMessage(controller.error!),
            onRetry: controller.refresh,
          );
        case PaginationPhase.initialLoading:
          return const Center(child: CircularProgressIndicator());
        case PaginationPhase.empty:
          return EmptyState(message: emptyMessage);
        case PaginationPhase.content:
        case PaginationPhase.loadingMore:
        case PaginationPhase.refreshing:
        case PaginationPhase.loadMoreError:
          break;
      }

      // 保留内容刷新中不显示尾部重试/加载（与 MovieGridView 行为一致）。
      final hasTail =
          controller.phase == PaginationPhase.loadingMore ||
          controller.phase == PaginationPhase.loadMoreError;
      return NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if ((notification is ScrollUpdateNotification ||
                  notification is ScrollEndNotification) &&
              notification.metrics.extentAfter < 200 &&
              controller.error == null &&
              controller.hasMore) {
            controller.fetchMore();
          }
          return false;
        },
        child: ListView.separated(
          itemCount: controller.items.length + (hasTail ? 1 : 0),
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            if (index < controller.items.length) {
              return itemBuilder(context, controller.items[index]);
            }
            if (controller.isLoading) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              );
            }
            return Center(
              child: TextButton(
                key: const Key('list-tail-retry'),
                onPressed: controller.fetchMore,
                child: const Text('重试'),
              ),
            );
          },
        ),
      );
    },
  );
}
