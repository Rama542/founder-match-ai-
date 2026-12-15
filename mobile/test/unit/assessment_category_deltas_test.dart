import 'package:flutter_test/flutter_test.dart';
import 'package:foundermatch/features/ai_assessment/presentation/ai_dashboard_screen.dart';
import 'package:foundermatch/shared/models/models.dart';

void main() {
  final now = DateTime.utc(2026, 12, 9);

  Assessment assessment(
    String id,
    DateTime createdAt, {
    String status = 'COMPLETED',
    String rubricVersion = 'rubric-1',
    List<Json>? categories,
  }) => Assessment({
    'id': id,
    'startupId': 'startup-1',
    'startupName': 'Test startup',
    'status': status,
    'overallScore': status == 'COMPLETED' ? 70 : null,
    'stars': status == 'COMPLETED' ? 4 : null,
    'label': 'Strong',
    'evidenceCompleteness': 80,
    'confidence': 'MEDIUM',
    'rubricVersion': rubricVersion,
    'createdAt': createdAt.toIso8601String(),
    'categories': categories ?? const [],
  });

  Json category(String key, num score, int maxScore) => {
    'key': key,
    'label': key,
    'score': score,
    'maxScore': maxScore,
    'rationale': null,
    'evidence': const [],
  };

  test(
    'uses nearest older completed assessment with the same nonempty rubric',
    () {
      final current = assessment(
        'current',
        now,
        categories: [category('market', 16, 20), category('team', 7, 10)],
      );
      final history = [
        assessment(
          'older',
          now.subtract(const Duration(days: 10)),
          categories: [category('market', 10, 20), category('team', 5, 10)],
        ),
        assessment(
          'nearest',
          now.subtract(const Duration(days: 1)),
          categories: [category('market', 13, 20), category('team', 6, 10)],
        ),
        assessment(
          'different-rubric',
          now.subtract(const Duration(hours: 1)),
          rubricVersion: 'rubric-2',
          categories: [category('market', 1, 20)],
        ),
        assessment(
          'incomplete',
          now.subtract(const Duration(minutes: 30)),
          status: 'INSUFFICIENT_DATA',
          categories: [category('market', 1, 20)],
        ),
      ];

      expect(categoryScoreDeltas(current, history), {
        'market': 3.0,
        'team': 1.0,
      });
    },
  );

  test('compares only matching category keys with the same maximum score', () {
    final current = assessment(
      'current',
      now,
      categories: [category('market', 15, 20), category('team', 7, 10)],
    );
    final nearest = assessment(
      'nearest',
      now.subtract(const Duration(days: 1)),
      categories: [category('market', 12, 25), category('traction', 5, 10)],
    );
    final older = assessment(
      'older',
      now.subtract(const Duration(days: 2)),
      categories: [category('market', 10, 20)],
    );

    expect(categoryScoreDeltas(current, [nearest, older]), isEmpty);
  });

  test(
    'hides deltas for incomplete assessments, blank rubrics, and no history',
    () {
      final complete = assessment(
        'current',
        now,
        categories: [category('market', 15, 20)],
      );
      final prior = assessment(
        'prior',
        now.subtract(const Duration(days: 1)),
        categories: [category('market', 12, 20)],
      );
      final incomplete = assessment(
        'incomplete',
        now,
        status: 'INSUFFICIENT_DATA',
        categories: [category('market', 15, 20)],
      );
      final blankRubric = assessment(
        'blank',
        now,
        rubricVersion: '  ',
        categories: [category('market', 15, 20)],
      );

      expect(categoryScoreDeltas(incomplete, [prior]), isEmpty);
      expect(categoryScoreDeltas(blankRubric, [prior]), isEmpty);
      expect(categoryScoreDeltas(complete, const []), isEmpty);
    },
  );
}
