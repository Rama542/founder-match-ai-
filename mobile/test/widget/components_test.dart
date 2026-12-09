import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foundermatch/app/app_shell.dart';
import 'package:foundermatch/core/design_system/app_theme.dart';
import 'package:foundermatch/core/widgets/ai_widgets.dart';
import 'package:foundermatch/core/widgets/feedback.dart';
import 'package:foundermatch/core/networking/api_exception.dart';
import 'package:foundermatch/features/ai_assessment/presentation/ai_dashboard_screen.dart';
import 'package:foundermatch/features/matchmaking/presentation/match_celebration.dart';
import 'package:foundermatch/shared/models/models.dart';

Widget wrap(Widget child, {Size size = const Size(400, 900)}) => MaterialApp(
  theme: AppTheme.light(),
  home: MediaQuery(
    data: MediaQueryData(size: size, disableAnimations: true),
    child: Scaffold(body: child),
  ),
);

void main() {
  testWidgets(
    'match celebration shows professional copy, compatibility and both actions',
    (tester) async {
      var messaged = false, continued = false;
      final me = Account.fromJson({
        'id': 'u1',
        'email': 'a@b.co',
        'fullName': 'Asha Rao',
        'role': 'FOUNDER',
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(400, 900),
              disableAnimations: true,
            ),
            child: MatchCelebrationOverlay(
              me: me,
              match: const {
                'compatibility': 94,
                'reasons': ['Invests in AgriTech, AI'],
                'otherUser': {'fullName': 'Meera Iyer'},
              },
              onMessage: () => messaged = true,
              onContinue: () => continued = true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 4));
      expect(find.text("It's a Match!"), findsOneWidget);
      expect(find.text('94% compatibility'), findsOneWidget);
      expect(find.text('Invests in AgriTech, AI'), findsOneWidget);
      await tester.tap(find.text('Send a Message'));
      await tester.tap(find.text('Continue Discovering'));
      expect(messaged && continued, isTrue);
    },
  );

  testWidgets(
    'AI assessment body renders completed score, stars and categories',
    (tester) async {
      final a = Assessment({
        'id': 'a1',
        'startupId': 's1',
        'startupName': 'AgroAI',
        'status': 'COMPLETED',
        'overallScore': 81,
        'stars': 4,
        'label': 'Strong',
        'evidenceCompleteness': 88,
        'confidence': 'MEDIUM',
        'rubricVersion': 'rubric-1.0.0',
        'createdAt': '2026-01-01T00:00:00Z',
        'categories': [
          {
            'key': 'market',
            'label': 'Market opportunity',
            'score': 16,
            'maxScore': 20,
            'rationale': 'ok',
            'evidence': [],
          },
          {
            'key': 'team',
            'label': 'Team & execution readiness',
            'score': 3,
            'maxScore': 10,
            'rationale': 'gap',
            'evidence': [],
          },
        ],
        'strengths': ['Market opportunity: well defined'],
        'risks': ['Short runway'],
        'recommendations': ['Validate demand'],
        'disclaimer': 'Not investment advice.',
      });
      await tester.pumpWidget(
        wrap(SingleChildScrollView(child: AssessmentBody(assessment: a))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Strong Assessment'), findsOneWidget);
      expect(find.bySemanticsLabel('4 out of 5 stars'), findsOneWidget);
      expect(find.text('16/20'), findsOneWidget);
      expect(find.text('Risk indicators'), findsOneWidget);
      expect(find.text('Short runway'), findsOneWidget);
    },
  );

  testWidgets(
    'AI assessment shows insufficient-data state without a fabricated score',
    (tester) async {
      final a = Assessment({
        'id': 'a2',
        'startupId': 's1',
        'status': 'INSUFFICIENT_DATA',
        'overallScore': null,
        'evidenceCompleteness': 20,
        'confidence': 'LOW',
        'createdAt': '2026-01-01T00:00:00Z',
        'categories': [],
        'missingInformation': ['Problem statement'],
      });
      await tester.pumpWidget(
        wrap(SingleChildScrollView(child: AssessmentBody(assessment: a))),
      );
      await tester.pumpAndSettle();
      expect(find.text('More information needed'), findsOneWidget);
      expect(find.textContaining('—'), findsOneWidget);
      expect(find.text('Problem statement'), findsOneWidget);
    },
  );

  testWidgets('score ring announces its value to screen readers', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const AIScoreRing(score: 72)));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('^Score 72 out of 100')),
      findsOneWidget,
    );
  });

  testWidgets(
    'error state distinguishes offline and configuration-required errors',
    (tester) async {
      await tester.pumpWidget(
        wrap(
          AppErrorState(error: ApiException('OFFLINE', 'x'), onRetry: () {}),
        ),
      );
      expect(find.text("You're currently offline."), findsOneWidget);
      await tester.pumpWidget(
        wrap(
          AppErrorState(
            error: ApiException('AI_PROVIDER_NOT_CONFIGURED', 'Set a key'),
          ),
        ),
      );
      expect(find.text('Configuration required'), findsOneWidget);
    },
  );

  testWidgets(
    'floating navigation bar shows five tabs, unread badge and reports taps',
    (tester) async {
      int? tapped;
      await tester.pumpWidget(
        wrap(
          Align(
            alignment: Alignment.bottomCenter,
            child: AnimatedNavigationBar(
              index: 0,
              badges: const [0, 0, 0, 3, 0],
              onTap: (i) => tapped = i,
            ),
          ),
        ),
      );
      expect(
        find.bySemanticsLabel(RegExp('^Messages, 3 unread')),
        findsOneWidget,
      );
      await tester.tap(find.bySemanticsLabel(RegExp('^Community')));
      expect(tapped, 1);
    },
  );
}
