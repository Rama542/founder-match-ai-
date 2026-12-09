import 'package:flutter_test/flutter_test.dart';
import 'package:foundermatch/app/router.dart';
import 'package:foundermatch/core/authentication/session_controller.dart';
import 'package:foundermatch/shared/models/models.dart';

Account account({String? role, bool verified = true, bool completed = true}) =>
    Account.fromJson({
      'id': 'u1',
      'email': 'a@b.co',
      'fullName': 'Asha Rao',
      'role': role,
      'emailVerified': verified,
      'profileCompleted': completed,
    });

SessionState authed(Account a, {bool deferred = false}) => SessionState(
  status: SessionStatus.authenticated,
  account: a,
  onboardingSeen: true,
  verificationDeferred: deferred,
);

void main() {
  String? r(SessionState s, String path) => sessionRedirect(s, Uri.parse(path));

  group('session restoration', () {
    test('unknown session goes to splash and remembers the deep link', () {
      expect(
        r(const SessionState(), '/messages/c1'),
        '/splash?from=%2Fmessages%2Fc1',
      );
    });
    test('restored session returns to the deep link after splash', () {
      expect(
        r(authed(account(role: 'FOUNDER')), '/splash?from=%2Fmessages%2Fc1'),
        '/messages/c1',
      );
    });
  });

  group('unauthenticated', () {
    const s = SessionState(status: SessionStatus.unauthenticated);
    test(
      'first launch shows onboarding',
      () => expect(r(s, '/discover'), '/onboarding'),
    );
    test(
      'after onboarding goes to login',
      () => expect(
        r(
          const SessionState(
            status: SessionStatus.unauthenticated,
            onboardingSeen: true,
          ),
          '/discover',
        ),
        '/login',
      ),
    );
    test('public routes are allowed', () {
      expect(r(s, '/register'), isNull);
      expect(r(s, '/reset-password?token=x'), isNull);
    });
  });

  group('onboarding gates', () {
    test(
      'no role → role selection',
      () => expect(r(authed(account()), '/discover'), '/role'),
    );
    test(
      'unverified email → verification',
      () => expect(
        r(authed(account(role: 'FOUNDER', verified: false)), '/discover'),
        '/verify-email',
      ),
    );
    test(
      'verification can be deferred',
      () => expect(
        r(
          authed(
            account(role: 'FOUNDER', verified: false, completed: false),
            deferred: true,
          ),
          '/discover',
        ),
        '/setup/founder',
      ),
    );
    test(
      'incomplete investor → investor wizard',
      () => expect(
        r(authed(account(role: 'INVESTOR', completed: false)), '/discover'),
        '/setup/investor',
      ),
    );
    test(
      'incomplete mentor → mentor setup',
      () => expect(
        r(authed(account(role: 'MENTOR', completed: false)), '/me'),
        '/setup/mentor',
      ),
    );
  });

  group('role-based access', () {
    test(
      'founder cannot open the investor pipeline',
      () =>
          expect(r(authed(account(role: 'FOUNDER')), '/pipeline'), '/discover'),
    );
    test(
      'investor can open the pipeline',
      () => expect(r(authed(account(role: 'INVESTOR')), '/pipeline'), isNull),
    );
    test(
      'investor cannot open the founder AI dashboard',
      () => expect(
        r(authed(account(role: 'INVESTOR')), '/ai/dashboard'),
        '/discover',
      ),
    );
    test(
      'completed users skip auth pages',
      () => expect(r(authed(account(role: 'FOUNDER')), '/login'), '/discover'),
    );
    test(
      'completed users may re-open the wizard in edit mode',
      () => expect(
        r(authed(account(role: 'FOUNDER')), '/setup/founder?edit=1'),
        isNull,
      ),
    );
  });
}
