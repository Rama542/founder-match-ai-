import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:foundermatch/core/authentication/session_controller.dart';
import 'package:foundermatch/core/design_system/app_theme.dart';
import 'package:foundermatch/core/networking/api_client.dart';
import 'package:foundermatch/core/networking/api_exception.dart';
import 'package:foundermatch/core/providers.dart';
import 'package:foundermatch/core/storage/token_storage.dart';
import 'package:foundermatch/features/ai_assistant/presentation/assistant_screen.dart';

typedef PostHandler = Future<Object?> Function(String path, Object? data);
typedef DeleteHandler = Future<Object?> Function(String path);

class FakeApiClient extends ApiClient {
  FakeApiClient(this.onPost, {this.onDelete})
    : super(TokenStorage(), onSessionExpired: () async {});

  final PostHandler onPost;
  final DeleteHandler? onDelete;

  @override
  Future<T> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? query,
  }) async => await onPost(path, data) as T;

  @override
  Future<T> delete<T>(String path, {Object? data}) async =>
      await onDelete!(path) as T;
}

Widget assistantApp(FakeApiClient api, {List<Json> conversations = const []}) =>
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        accountProvider.overrideWith((ref) => null),
        aiStatusProvider.overrideWith(
          (ref) async => {
            'available': true,
            'assistantConfigured': true,
            'assistantProvider': 'OpenAI',
          },
        ),
        aiConversationsProvider.overrideWith((ref) async => conversations),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const AssistantScreen(),
      ),
    );

void main() {
  testWidgets(
    'provider failure adopts its conversation ID and retry regenerates',
    (tester) async {
      final paths = <String>[];
      final api = FakeApiClient((path, _) async {
        paths.add(path);
        if (path == '/ai/pitch-assistant') {
          throw ApiException(
            'AI_PROVIDER_ERROR',
            'Provider unavailable',
            details: {'conversationId': 'conversation-1'},
          );
        }
        if (paths.length == 2) {
          return {
            'conversationId': 'conversation-1',
            'reply': {'role': 'assistant', 'content': 'A stronger pitch'},
          };
        }
        throw ApiException('AI_PROVIDER_ERROR', 'Provider unavailable');
      });
      await tester.pumpWidget(assistantApp(api));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Review my pitch');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(paths, [
        '/ai/pitch-assistant',
        '/ai/conversations/conversation-1/regenerate',
      ]);
      expect(find.text('A stronger pitch'), findsOneWidget);

      await tester.tap(find.byTooltip('Regenerate'));
      await tester.pumpAndSettle();
      expect(find.text('A stronger pitch'), findsOneWidget);
      expect(find.text('Provider unavailable'), findsOneWidget);
    },
  );

  testWidgets('without an ID, retry restores the draft for a manual resend', (
    tester,
  ) async {
    var calls = 0;
    final paths = <String>[];
    final api = FakeApiClient((path, _) async {
      calls++;
      paths.add(path);
      if (calls == 1) {
        throw ApiException('AI_PROVIDER_ERROR', 'Provider unavailable');
      }
      return {
        'conversationId': 'conversation-2',
        'reply': {'role': 'assistant', 'content': 'Try this pitch'},
      };
    });
    await tester.pumpWidget(assistantApp(api));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Please retry this');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();

    expect(find.text('Edit message'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Please retry this',
    );
    await tester.tap(find.text('Edit message'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Please retry this',
    );

    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(paths, ['/ai/pitch-assistant', '/ai/pitch-assistant']);
    expect(find.text('Please retry this'), findsOneWidget);
    expect(find.text('Try this pitch'), findsOneWidget);
  });

  testWidgets(
    'unconfirmed send failure cannot retry an older assistant answer',
    (tester) async {
      final followUp = Completer<Object?>();
      var calls = 0;
      final paths = <String>[];
      final api = FakeApiClient((path, _) async {
        calls++;
        paths.add(path);
        if (calls == 1) {
          return {
            'conversationId': 'conversation-3',
            'reply': {'role': 'assistant', 'content': 'Previous answer'},
          };
        }
        return followUp.future;
      });
      await tester.pumpWidget(assistantApp(api));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'A follow-up');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(find.text('Previous answer'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Another question');
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('New conversation'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('Conversation history'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );

      followUp.completeError(
        ApiException('AI_PROVIDER_ERROR', 'Provider unavailable'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Edit message'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Previous answer'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Another question',
      );

      await tester.tap(find.text('Edit message'));
      await tester.pumpAndSettle();
      expect(paths, ['/ai/pitch-assistant', '/ai/pitch-assistant']);
    },
  );

  testWidgets(
    'deleting the selected conversation stays busy and starts a new chat',
    (tester) async {
      final deletion = Completer<Object?>();
      final conversations = <Json>[
        {
          'id': 'conversation-4',
          'title': 'First pitch',
          'updatedAt': '2026-12-09T00:00:00Z',
        },
      ];
      final api = FakeApiClient(
        (path, _) async => {
          'conversationId': 'conversation-4',
          'reply': {'role': 'assistant', 'content': 'Old answer'},
        },
        onDelete: (path) {
          expect(path, '/ai/conversations/conversation-4');
          conversations.clear();
          return deletion.future;
        },
      );
      await tester.pumpWidget(assistantApp(api, conversations: conversations));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(find.text('Old answer'), findsOneWidget);

      await tester.tap(find.byTooltip('Conversation history'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete conversation'));
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

      deletion.complete(null);
      await tester.pumpAndSettle();
      expect(find.text('Old answer'), findsNothing);
      expect(
        find.text('How can I help with your startup today?'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
    },
  );
}
