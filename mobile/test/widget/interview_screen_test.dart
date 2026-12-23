import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foundermatch/core/design_system/app_theme.dart';
import 'package:foundermatch/core/networking/api_client.dart';
import 'package:foundermatch/core/providers.dart';
import 'package:foundermatch/core/storage/token_storage.dart';
import 'package:foundermatch/features/ai_interview/data/interview_models.dart';
import 'package:foundermatch/features/ai_interview/presentation/interview_screens.dart';

class FakeApi extends ApiClient {
  FakeApi(this.onPost) : super(TokenStorage(), onSessionExpired: () async {});
  final Future<Object?> Function(String path, Object? data) onPost;
  final posts = <(String, Object?)>[];

  @override
  Future<T> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? query,
  }) async {
    posts.add((path, data));
    return await onPost(path, data) as T;
  }
}

Json turn(String topic, String q, {String? answer, bool followUp = false}) => {
  'topic': topic,
  'label': topic,
  'question': q,
  'answer': answer,
  'followUp': followUp,
  'skipped': false,
};

Json inProgress(List<Json> turns, Json? current, int answered) => {
  'id': 'iv1',
  'status': 'IN_PROGRESS',
  'turns': turns,
  'currentQuestion': current,
  'answeredTopics': answered,
  'totalTopics': 9,
  'report': null,
  'applicableFields': <String>[],
  'appliedAt': null,
  'createdAt': '2026-12-24T10:00:00Z',
};

final completed = {
  ...inProgress(
    [turn('problem', 'What problem?', answer: 'Crop disease.')],
    null,
    9,
  ),
  'status': 'COMPLETED',
  'applicableFields': ['problem'],
  'report': {
    'overallScore': 68,
    'label': 'Solid',
    'summary': 'You scored 68/100 on interview clarity (solid).',
    'topics': [
      {
        'key': 'problem',
        'label': 'Problem',
        'score': 8.5,
        'maxScore': 10,
        'answered': true,
        'feedback': 'Clear and specific.',
      },
      {
        'key': 'market',
        'label': 'Market size',
        'score': 0,
        'maxScore': 10,
        'answered': false,
        'feedback': 'Not answered.',
      },
    ],
    'strengths': ['Problem: clear and specific answer'],
    'improvements': ['Market size: build a bottom-up estimate.'],
    'disclaimer':
        'This score measures how clearly you answered. It is not a prediction of startup success.',
  },
};

Widget app(FakeApi api, Json initial) => ProviderScope(
  overrides: [
    apiClientProvider.overrideWithValue(api),
    interviewProvider.overrideWith(
      (ref, id) async => Interview.fromJson(initial),
    ),
  ],
  child: MaterialApp(
    theme: AppTheme.light(),
    home: const InterviewScreen(id: 'iv1'),
  ),
);

void main() {
  testWidgets('answers the open question and shows the follow-up', (
    tester,
  ) async {
    final first = {
      'topic': 'problem',
      'label': 'Problem',
      'text': 'What problem are you solving?',
      'hint': 'Be specific.',
      'followUp': false,
    };
    final api = FakeApi(
      (path, data) async => inProgress(
        [
          turn(
            'problem',
            'What problem are you solving?',
            answer: 'Farming is hard.',
          ),
        ],
        {
          'topic': 'problem',
          'label': 'Problem',
          'text': 'How big is that pain in numbers?',
          'hint': 'Be specific.',
          'followUp': true,
        },
        0,
      ),
    );
    await tester.pumpWidget(
      app(
        api,
        inProgress(
          [turn('problem', 'What problem are you solving?')],
          first,
          0,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('What problem are you solving?'), findsOneWidget);
    expect(find.text('0 of 9 topics'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Farming is hard.');
    await tester.pump();
    await tester.tap(find.text('Send answer'));
    await tester.pumpAndSettle();

    expect(api.posts.single.$1, '/interviews/iv1/answer');
    expect(api.posts.single.$2, {'answer': 'Farming is hard.'});
    expect(find.text('Farming is hard.'), findsOneWidget); // answer bubble
    expect(find.text('FOLLOW-UP'), findsOneWidget);
    expect(find.text('How big is that pain in numbers?'), findsOneWidget);
  });

  testWidgets('skip sends a skip, not an empty answer', (tester) async {
    final q = {
      'topic': 'market',
      'label': 'Market size',
      'text': 'How large is the market?',
      'hint': 'Bottom-up.',
      'followUp': false,
    };
    final api = FakeApi(
      (path, data) async =>
          inProgress([turn('market', 'How large is the market?')], q, 3),
    );
    await tester.pumpWidget(
      app(api, inProgress([turn('market', 'How large is the market?')], q, 3)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip question'));
    await tester.pumpAndSettle();
    expect(api.posts.single.$1, '/interviews/iv1/answer');
    expect(api.posts.single.$2, {'skip': true});
  });

  testWidgets('a completed interview shows its report and applies answers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = FakeApi(
      (path, data) async => {
        'startupId': 's1',
        'updatedFields': ['problem'],
      },
    );
    await tester.pumpWidget(app(api, completed));
    await tester.pumpAndSettle();

    expect(find.text('Solid'), findsOneWidget);
    expect(find.text('8.5/10'), findsOneWidget);
    expect(find.text('Skipped'), findsOneWidget);
    expect(find.text('Problem: clear and specific answer'), findsOneWidget);
    expect(find.textContaining('not a prediction'), findsOneWidget);

    await tester.tap(find.text('Apply answers to profile'));
    await tester.pumpAndSettle();
    expect(find.text('Problem'), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
    await tester.pumpAndSettle();
    expect(api.posts.single.$1, '/interviews/iv1/apply');
    expect(api.posts.single.$2, {
      'topics': ['problem'],
    });
  });

  test('model parses progress, history and the open question', () {
    final i = Interview.fromJson(
      inProgress(
        [turn('problem', 'Q1', answer: 'A1'), turn('customer', 'Q2')],
        {
          'topic': 'customer',
          'label': 'Target customer',
          'text': 'Q2',
          'hint': '',
          'followUp': false,
        },
        1,
      ),
    );
    expect(i.completed, isFalse);
    expect(i.history.map((t) => t.question), ['Q1']);
    expect(i.currentQuestion?.label, 'Target customer');
    expect(i.progress, closeTo(1 / 9, 1e-9));
  });
}
