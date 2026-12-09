import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foundermatch/core/design_system/app_theme.dart';
import 'package:foundermatch/core/networking/api_exception.dart';
import 'package:foundermatch/core/widgets/feedback.dart';

void main() {
  testWidgets('a 404 shows a not-found state with no pointless retry', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppErrorState(
            error: ApiException('NOT_FOUND', 'Post not found', status: 404),
            onRetry: () {},
          ),
        ),
      ),
    );
    expect(find.text("We couldn't find that"), findsOneWidget);
    expect(find.text('Post not found'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Something went wrong'), findsNothing);
  });

  testWidgets('other server errors still offer a retry', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppErrorState(
            error: ApiException('INTERNAL', 'Server error', status: 500),
            onRetry: () {},
          ),
        ),
      ),
    );
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
