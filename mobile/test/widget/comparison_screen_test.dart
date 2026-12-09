import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foundermatch/core/design_system/app_theme.dart';
import 'package:foundermatch/features/startup_comparison/presentation/comparison_screen.dart';

void main() {
  for (final ids in ['', 'only-one', ',']) {
    testWidgets(
      'compare opened with "$ids" guides to the pipeline instead of erroring',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light(),
              home: ComparisonScreen(ids: ids),
            ),
          ),
        );
        expect(find.text('Pick startups to compare'), findsOneWidget);
        expect(find.text('Open pipeline'), findsOneWidget);
        expect(find.textContaining('Something went wrong'), findsNothing);
      },
    );
  }
}
