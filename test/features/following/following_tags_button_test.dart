import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/widgets/following_tags_button.dart';

void main() {
  testWidgets('未关注显示空心书签图标', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FollowingTagsButton(
            following: false,
            enabled: true,
            onPressed: () {},
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.bookmark_border), findsOneWidget);
    expect(find.byIcon(Icons.bookmark), findsNothing);
  });

  testWidgets('已关注显示实心书签图标', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FollowingTagsButton(
            following: true,
            enabled: true,
            onPressed: () {},
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.bookmark), findsOneWidget);
  });

  testWidgets('enabled=false 时禁用按钮', (tester) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FollowingTagsButton(
            following: false,
            enabled: false,
            onPressed: () => pressed = true,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(IconButton));
    expect(pressed, isFalse);
  });
}
