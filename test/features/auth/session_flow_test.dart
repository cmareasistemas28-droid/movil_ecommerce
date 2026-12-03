import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cibermax_movil/features/auth/data/repositories/api_auth_repository.dart';
import 'package:cibermax_movil/features/auth/domain/entities/auth_session.dart';
import 'package:cibermax_movil/features/auth/domain/entities/registration_failure.dart';
import 'package:cibermax_movil/features/auth/domain/repositories/google_identity.dart';
import 'package:cibermax_movil/features/auth/domain/repositories/session_storage.dart';
import 'package:cibermax_movil/features/auth/presentation/providers/auth_controller.dart';

import 'auth_test.dart' show request, sessionBody, jsonResponse;

class GoogleIdentityStub implements GoogleIdentity {
  String? idToken = 'google-id-token';
  int authentications = 0, signOuts = 0;
  @override
  Future<String?> authenticate() async {
    authentications++;
    return idToken;
  }

  @override
  Future<void> signOut() async {
    signOuts++;
  }
}

Map<String, Object> challengeBody() => {
  'data': {
    'requiere_registro': true,
    'registro_token': 'short-lived-registration-token',
    'cuenta': {
      'email': 'ana@example.test',
      'nombres': 'Ana',
      'apellidos': 'Quispe Rojas',
      'foto': null,
    },
  },
};

void main() {
  test('login sends usuario, waits for protected profile and stores only confirmed identity', () async {
    final profile = Completer<http.Response>();
    final client = MockClient((message) async {
      expect(message.headers['Accept'], 'application/json');
      expect(message.headers['Content-Type'], contains('application/json'));
      if (message.url.path.endsWith('/login')) {
        final body = jsonDecode(message.body) as Map;
        expect(body['usuario'], 'ana@example.test');
        expect(body.containsKey('email'), isFalse);
        expect(body['password'], 'existing-password');
        return jsonResponse(sessionBody(), 200);
      }
      expect(message.method, 'GET');
      expect(
        message.headers['Authorization'],
        'Bearer test-registration-token',
      );
      return profile.future;
    });
    addTearDown(client.close);
    final auth = AuthController(
      repository: ApiAuthRepository(client: client),
      storage: MemorySessionStorage(),
    );
    addTearDown(auth.dispose);
    final operation = auth.login(' ana@example.test ', 'existing-password');
    await Future<void>.delayed(Duration.zero);
    expect(auth.busy, isTrue);
    expect(auth.isSignedIn, isFalse);
    profile.complete(
      jsonResponse({
        'data': {
          ...sessionBody()['usuario'] as Map,
          'nombres': 'Ana actualizada',
          'fecha_nacimiento': '1999-04-15',
        },
      }, 200),
    );
    await operation;
    expect(auth.user!.firstNames, 'Ana actualizada');
    expect(auth.user!.birthDate, DateTime(1999, 4, 15));
    expect(auth.busy, isFalse);
  });

  test('existing Google customer loads profile, logs out remotely with no body and clears Google', () async {
    final google = GoogleIdentityStub();
    final storage = MemorySessionStorage();
    final calls = <String>[];
    final client = MockClient((message) async {
      calls.add(message.url.path.split('/').last);
      if (message.url.path.endsWith('/google')) {
        expect(jsonDecode(message.body)['id_token'], 'google-id-token');
        return jsonResponse(sessionBody(), 200);
      }
      if (message.url.path.endsWith('/perfil')) {
        return jsonResponse({'data': sessionBody()['usuario']}, 200);
      }
      expect(message.url.path.endsWith('/logout'), isTrue);
      expect(message.method, 'POST');
      expect(message.body, isEmpty);
      expect(
        message.headers['Authorization'],
        'Bearer test-registration-token',
      );
      return http.Response('', 204);
    });
    addTearDown(client.close);
    final auth = AuthController(
      repository: ApiAuthRepository(client: client),
      storage: storage,
      googleIdentity: google,
    );
    addTearDown(auth.dispose);
    expect(await auth.signInWithGoogle(), isNull);
    expect(auth.isSignedIn, isTrue);
    expect((await storage.read())!.usedGoogle, isTrue);
    expect(await auth.signOut(), isTrue);
    expect(calls, ['google', 'perfil', 'logout']);
    expect(google.signOuts, 1);
    expect(auth.user, isNull);
    expect(await storage.read(), isNull);
  });

  test(
    'new Google account stays a guest until completion without email/password',
    () async {
      final storage = MemorySessionStorage();
      final google = GoogleIdentityStub();
      final client = MockClient((message) async {
        if (message.url.path.endsWith('/google')) {
          return jsonResponse(challengeBody(), 200);
        }
        if (message.url.path.endsWith('/google/registro')) {
          final body = jsonDecode(message.body) as Map;
          expect(body['registro_token'], 'short-lived-registration-token');
          for (final field in ['email', 'password', 'password_confirmation']) {
            expect(body.containsKey(field), isFalse);
          }
          expect(body['acepta_terminos'], isTrue);
          return jsonResponse(sessionBody(), 201);
        }
        return jsonResponse({'data': sessionBody()['usuario']}, 200);
      });
      addTearDown(client.close);
      final auth = AuthController(
        repository: ApiAuthRepository(client: client),
        storage: storage,
        googleIdentity: google,
      );
      addTearDown(auth.dispose);
      final challenge = await auth.signInWithGoogle();
      expect(challenge!.email, 'ana@example.test');
      expect(auth.isSignedIn, isFalse);
      expect(await storage.read(), isNull);
      await auth.completeGoogleRegistration(challenge, request);
      expect(auth.isSignedIn, isTrue);
      expect(auth.session!.usedGoogle, isTrue);
    },
  );

  test('canceling Google never contacts API or creates a session', () async {
    var calls = 0;
    final google = GoogleIdentityStub()..idToken = null;
    final client = MockClient((_) async {
      calls++;
      return jsonResponse({}, 500);
    });
    addTearDown(client.close);
    final auth = AuthController(
      repository: ApiAuthRepository(client: client),
      storage: MemorySessionStorage(),
      googleIdentity: google,
    );
    addTearDown(auth.dispose);
    expect(await auth.signInWithGoogle(), isNull);
    expect(calls, 0);
    expect(auth.isSignedIn, isFalse);
  });

  for (final status in [401, 503]) {
    test(
      'restoration with $status does not expose unverified cached profile',
      () async {
        final storage = MemorySessionStorage();
        await storage.write(AuthSession.fromJson(sessionBody()));
        final client = MockClient(
          (_) async =>
              jsonResponse({'message': 'Sesión no disponible.'}, status),
        );
        addTearDown(client.close);
        final auth = AuthController(
          repository: ApiAuthRepository(client: client),
          storage: storage,
        );
        addTearDown(auth.dispose);
        await auth.restore();
        expect(auth.isSignedIn, isFalse);
        expect(auth.user, isNull);
        expect(await storage.read(), status == 401 ? isNull : isNotNull);
        expect(auth.hasPendingSession, status != 401);
      },
    );
  }

  for (final status in [401, 503]) {
    test(
      'logout $status clears an invalid session or preserves it for retry on server failure',
      () async {
        final storage = MemorySessionStorage();
        await storage.write(AuthSession.fromJson(sessionBody()));
        final client = MockClient(
          (message) async => message.method == 'GET'
              ? jsonResponse({'data': sessionBody()['usuario']}, 200)
              : jsonResponse({'message': 'Servidor no disponible.'}, status),
        );
        addTearDown(client.close);
        final auth = AuthController(
          repository: ApiAuthRepository(client: client),
          storage: storage,
        );
        addTearDown(auth.dispose);
        await auth.restore();
        expect(auth.isSignedIn, isTrue);
        expect(await auth.signOut(), status == 401);
        expect(auth.isSignedIn, status != 401);
        expect(await storage.read(), status == 401 ? isNull : isNotNull);
      },
    );
  }

  test(
    'profile retry after account creation never repeats registration',
    () async {
      var registrations = 0, reads = 0;
      final client = MockClient((message) async {
        if (message.method == 'POST') {
          registrations++;
          return jsonResponse(sessionBody(), 201);
        }
        if (++reads == 1) {
          return jsonResponse({'message': 'Inténtalo de nuevo.'}, 503);
        }
        return jsonResponse({'data': sessionBody()['usuario']}, 200);
      });
      addTearDown(client.close);
      final auth = AuthController(
        repository: ApiAuthRepository(client: client),
        storage: MemorySessionStorage(),
      );
      addTearDown(auth.dispose);
      await expectLater(
        auth.register(request),
        throwsA(isA<RegistrationFailure>()),
      );
      expect(auth.isSignedIn, isFalse);
      expect(auth.hasPendingSession, isTrue);
      await expectLater(
        auth.login('other@example.test', 'password'),
        throwsA(isA<RegistrationFailure>()),
      );
      await expectLater(
        auth.signInWithGoogle(),
        throwsA(isA<RegistrationFailure>()),
      );
      await auth.register(request);
      expect(auth.isSignedIn, isTrue);
      expect(registrations, 1);
      expect(reads, 2);
    },
  );

  test(
    'recovery displays the API message and preserves throttling field errors',
    () async {
      var attempts = 0;
      final client = MockClient((message) async {
        expect(message.url.path.endsWith('/recuperar'), isTrue);
        expect(jsonDecode(message.body), {'email': 'ana@example.test'});
        return ++attempts == 1
            ? jsonResponse({
                'message':
                    'Si el correo está registrado, te llegará un enlace.',
              }, 200)
            : jsonResponse({
                'message': 'Espera un minuto.',
                'errors': {
                  'email': ['Ya te enviamos un enlace.'],
                },
              }, 422);
      });
      addTearDown(client.close);
      final repo = ApiAuthRepository(client: client);
      expect(
        await repo.recoverPassword(' ana@example.test '),
        startsWith('Si el correo'),
      );
      await expectLater(
        repo.recoverPassword('ana@example.test'),
        throwsA(
          isA<RegistrationFailure>().having(
            (e) => e.fields['email'],
            'email',
            'Ya te enviamos un enlace.',
          ),
        ),
      );
    },
  );
}
