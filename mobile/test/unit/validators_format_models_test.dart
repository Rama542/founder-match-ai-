import 'package:flutter_test/flutter_test.dart';
import 'package:foundermatch/core/utilities/format.dart';
import 'package:foundermatch/core/widgets/inputs.dart';
import 'package:foundermatch/shared/models/models.dart';

void main() {
  group('Validators (authentication forms)', () {
    test('email', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('not-an-email'), isNotNull);
      expect(Validators.email('founder@agro.ai'), isNull);
    });
    test('password policy mirrors the backend', () {
      expect(Validators.password('short1'), isNotNull);
      expect(Validators.password('allletters'), isNotNull);
      expect(Validators.password('12345678'), isNotNull);
      expect(Validators.password('Secure123'), isNull);
    });
    test('password strength meter', () {
      expect(Validators.strength(''), 0);
      expect(Validators.strength('abcdefgh'), 1);
      expect(Validators.strength('Abcdefgh1234!x'), 4);
    });
    test('url', () {
      expect(Validators.url(''), isNull);
      expect(Validators.url('linkedin.com/in/x'), isNotNull);
      expect(Validators.url('https://linkedin.com/in/x'), isNull);
    });
  });

  group('Money formatting', () {
    test('INR uses lakh / crore', () {
      expect(Fmt.money(5000000), '₹50L');
      expect(Fmt.money(20000000), '₹2Cr');
      expect(Fmt.money(25000000), '₹2.5Cr');
      expect(Fmt.range(2500000, 20000000), '₹25L–₹2Cr');
      expect(Fmt.money(null), '—');
    });
    test('open ranges', () {
      expect(Fmt.range(null, null), 'Flexible');
      expect(Fmt.range(100000, null), '₹1L+');
    });
  });

  group('Models', () {
    test('ChatMessage parses and copies delivery state', () {
      final m = ChatMessage.fromJson({
        'id': 'm1',
        'conversationId': 'c1',
        'senderId': 'u1',
        'clientId': 'abc12345',
        'body': 'Hi',
        'createdAt': '2026-01-01T10:00:00.000Z',
        'deliveredAt': null,
        'readAt': null,
        'attachments': [
          {
            'id': 'a1',
            'name': 'deck.pdf',
            'mimeType': 'application/pdf',
            'url': 'https://x',
            'sizeBytes': 2048,
          },
        ],
      });
      expect(m.attachments.single.isImage, isFalse);
      final read = m.copyWith(readAt: DateTime(2026));
      expect(read.readAt, isNotNull);
      expect(read.clientId, 'abc12345');
    });

    test('DiscoveryCard differentiates investor and startup cards', () {
      final inv = DiscoveryCard({
        'kind': 'INVESTOR',
        'userId': 'i1',
        'fullName': 'Meera',
        'investor': {
          'industries': [
            {'slug': 'ai', 'name': 'Artificial Intelligence'},
          ],
        },
        'compatibility': {
          'available': true,
          'score': 94,
          'reasons': ['Invests in AI'],
          'breakdown': {'industry': 1},
        },
      });
      expect(inv.isInvestor, isTrue);
      expect(inv.compatibility.score, 94);
      expect(inv.industryNames, ['Artificial Intelligence']);
      final st = DiscoveryCard({
        'kind': 'STARTUP',
        'userId': 'f1',
        'fullName': 'Ravi',
        'startup': {'name': 'AgroAI'},
        'compatibility': {'available': false},
      });
      expect(st.title, 'AgroAI');
      expect(st.compatibility.score, isNull);
    });

    test('Assessment exposes categories and insufficient-data state', () {
      final a = Assessment({
        'id': 'a1',
        'startupId': 's1',
        'status': 'INSUFFICIENT_DATA',
        'overallScore': null,
        'evidenceCompleteness': 30,
        'confidence': 'LOW',
        'createdAt': '2026-01-01T00:00:00Z',
        'categories': [
          {
            'key': 'market',
            'label': 'Market opportunity',
            'score': 5,
            'maxScore': 20,
            'rationale': 'x',
            'evidence': [],
          },
        ],
      });
      expect(a.completed, isFalse);
      expect(a.categories.single.ratio, 0.25);
    });
  });
}
