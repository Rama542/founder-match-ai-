import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:foundermatch/core/design_system/app_theme.dart';
import 'package:foundermatch/core/networking/api_client.dart';
import 'package:foundermatch/core/providers.dart';
import 'package:foundermatch/core/storage/token_storage.dart';
import 'package:foundermatch/features/ai_assessment/presentation/ai_dashboard_screen.dart';
import 'package:foundermatch/shared/models/models.dart';

class DelayedApiClient extends ApiClient {
  DelayedApiClient(this.response)
    : super(TokenStorage(), onSessionExpired: () async {});

  final Completer<Object?> response;
  bool postStarted = false;

  @override
  Future<T> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? query,
  }) async {
    postStarted = true;
    return await response.future as T;
  }
}

void main() {
  testWidgets(
    'assessment completion after unmount does not use the disposed ref',
    (tester) async {
      final response = Completer<Object?>();
      final api = DelayedApiClient(response);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(api),
            myStartupProvider.overrideWith(
              (ref) async => Startup({
                'id': 'startup-1',
                'ownerId': 'founder-1',
                'name': 'Test startup',
              }),
            ),
            assessmentHistoryProvider('startup-1').overrideWith(
              (ref) async => [
                Assessment({
                  'id': 'assessment-1',
                  'startupId': 'startup-1',
                  'startupName': 'Test startup',
                  'status': 'COMPLETED',
                  'overallScore': 70,
                  'stars': 4,
                  'label': 'Strong',
                  'evidenceCompleteness': 80,
                  'confidence': 'MEDIUM',
                  'rubricVersion': 'rubric-1',
                  'createdAt': '2026-12-08T00:00:00Z',
                  'categories': const [],
                }),
              ],
            ),
            investorRecsProvider(
              'startup-1',
            ).overrideWith((ref) async => const []),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const AIDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Run New Assessment'));
      await tester.pump();
      expect(api.postStarted, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      response.complete({'id': 'assessment-2'});
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}
