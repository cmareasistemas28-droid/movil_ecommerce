import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cibermax_movil/app/app.dart';
import 'package:cibermax_movil/features/auth/data/repositories/api_auth_repository.dart';
import 'package:google_sign_in/google_sign_in.dart' hide GoogleIdentity;
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart'
    as platform;
import 'package:cibermax_movil/features/auth/data/repositories/native_google_identity.dart';
import 'package:cibermax_movil/features/auth/domain/entities/registration_failure.dart';

class _GooglePlatform extends platform.GoogleSignInPlatform {
  int initializations = 0, choices = 0, signOuts = 0;
  bool failInitialization = true;
  GoogleSignInException? failure;
  String? idToken = 'google-id-token';
  platform.InitParameters? configuration;
  @override
  Future<void> init(platform.InitParameters params) async {
    initializations++;
    if (failInitialization) {
      failInitialization = false;
      throw const GoogleSignInException(
        code: GoogleSignInExceptionCode.interrupted,
      );
    }
    configuration = params;
  }

  @override
  bool supportsAuthenticate() => true;
  @override
  Stream<platform.AuthenticationEvent>? get authenticationEvents =>
      const Stream.empty();
  @override
  Future<platform.AuthenticationResults> authenticate(
    platform.AuthenticateParameters params,
  ) async {
    choices++;
    if (failure != null) throw failure!;
    return platform.AuthenticationResults(
      user: const platform.GoogleSignInUserData(
        id: 'test-google-user',
        email: 'customer@example.test',
      ),
      authenticationTokens: platform.AuthenticationTokenData(idToken: idToken),
    );
  }

  @override
  Future<void> signOut(platform.SignOutParams params) async {
    signOuts++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final native = _GooglePlatform();
  final identity = NativeGoogleIdentity();
  setUpAll(() => platform.GoogleSignInPlatform.instance = native);
  setUp(() {
    native.failure = null;
    native.idToken = 'google-id-token';
  });

  test(
    'failed initialization can be retried and uses the supplied web client',
    () async {
      await expectLater(
        identity.authenticate(),
        throwsA(isA<RegistrationFailure>()),
      );
      expect(await identity.authenticate(), 'google-id-token');
      expect(native.initializations, 2);
      expect(
        native.configuration!.serverClientId,
        NativeGoogleIdentity.serverClientId,
      );
      expect(native.configuration!.clientId, isNull);
    },
  );

  test('Android cancellation after account selection is visible instead of silently returning null', () async {
    native.failure = const GoogleSignInException(
      code: GoogleSignInExceptionCode.canceled,
      description: 'Internal provider detail that must not be shown.',
    );
    await expectLater(
      identity.authenticate(),
      throwsA(
        isA<RegistrationFailure>()
            .having(
              (e) => e.message,
              'message',
              contains('Si elegiste tu cuenta'),
            )
            .having(
              (e) => e.message,
              'sanitized message',
              isNot(contains('Internal provider')),
            ),
      ),
    );
  });

  testWidgets(
    'a canceled native result shows feedback and keeps the customer signed out',
    (tester) async {
      native.failure = const GoogleSignInException(
        code: GoogleSignInExceptionCode.canceled,
      );
      var apiCalls = 0;
      final client = MockClient((_) async {
        apiCalls++;
        return http.Response('{}', 500);
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        CibermaxApp(
          authRepository: ApiAuthRepository(client: client),
          googleIdentity: identity,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Perfil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar con Google'));
      // The SDK initialization was completed by the preceding native unit
      // tests outside the widget test's fake clock.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.textContaining('Si elegiste tu cuenta'), findsOneWidget);
      expect(find.text('Mi cuenta'), findsNothing);
      expect(find.text('Continuar con Google'), findsOneWidget);
      expect(apiCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  for (final code in [
    GoogleSignInExceptionCode.clientConfigurationError,
    GoogleSignInExceptionCode.providerConfigurationError,
    GoogleSignInExceptionCode.interrupted,
  ]) {
    test('native $code is translated without creating a session', () async {
      native.failure = GoogleSignInException(code: code);
      await expectLater(
        identity.authenticate(),
        throwsA(isA<RegistrationFailure>()),
      );
    });
  }

  test(
    'a missing idToken is rejected and a fresh choice works afterwards',
    () async {
      native.idToken = null;
      await expectLater(
        identity.authenticate(),
        throwsA(isA<RegistrationFailure>()),
      );
      native.idToken = 'new-google-id-token';
      expect(await identity.authenticate(), 'new-google-id-token');
      final before = native.signOuts;
      await identity.signOut();
      expect(native.signOuts, before + 1);
    },
  );
}
