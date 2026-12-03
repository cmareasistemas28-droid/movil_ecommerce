import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cibermax_movil/features/auth/data/repositories/api_auth_repository.dart';
import 'package:cibermax_movil/features/auth/data/repositories/secure_session_storage.dart';
import 'package:cibermax_movil/features/auth/domain/entities/auth_session.dart';
import 'package:cibermax_movil/features/auth/domain/entities/registration_request.dart';
import 'package:cibermax_movil/features/auth/domain/entities/registration_failure.dart';
import 'package:cibermax_movil/features/auth/domain/registration_validation.dart';
import 'package:cibermax_movil/features/auth/domain/repositories/session_storage.dart';
import 'package:cibermax_movil/features/auth/presentation/providers/auth_controller.dart';
import 'package:cibermax_movil/app/data/preferences_customer_account_repository.dart';
import 'package:cibermax_movil/app/store/customer_account.dart';
import 'package:shared_preferences/shared_preferences.dart';

const request = RegistrationRequest(
  firstNames: 'Ana',
  lastNames: 'Quispe Rojas',
  documentType: 'DNI',
  documentNumber: '45678912',
  email: 'ana@example.test',
  phone: '987654321',
  password: 'AnQu#2026!x',
  confirmation: 'AnQu#2026!x',
  acceptsTerms: true,
);
Map<String, Object> sessionBody() => {
  'token': 'test-registration-token',
  'token_type': 'Bearer',
  'usuario': {
    'id_usuario': 101,
    'nombres': 'Ana',
    'apellidos': 'Quispe Rojas',
    'email': 'ana@example.test',
    'telefono': '987654321',
    'tipo_documento': 'DNI',
    'numero_documento': '45678912',
    'password': 'server-hash-not-to-store',
  },
};
http.Response jsonResponse(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

class FailingStorage extends MemorySessionStorage {
  bool failWrite = true;
  bool failClear = true;
  @override
  Future<void> write(AuthSession session) async {
    if (failWrite) throw StateError('Storage unavailable');
    await super.write(session);
  }

  @override
  Future<void> clear() async {
    if (failClear) throw StateError('Storage unavailable');
    await super.clear();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'validates all document types and the exact password, phone and name rules',
    () {
      expect(RegistrationValidation.document('DNI', '45678912'), isNull);
      expect(RegistrationValidation.document('DNI', '1234'), isNotNull);
      expect(RegistrationValidation.document('CE', 'ABC123456'), isNull);
      expect(RegistrationValidation.document('CE', 'ABC-123456'), isNotNull);
      for (final prefix in ['10', '15', '16', '17', '20']) {
        expect(
          RegistrationValidation.document('RUC', '${prefix}123456789'),
          isNull,
        );
      }
      expect(RegistrationValidation.document('RUC', '99123456789'), isNotNull);
      expect(RegistrationValidation.phone('987654321'), isNull);
      for (final phone in ['98765432', '+51987654321', '887654321']) {
        expect(RegistrationValidation.phone(phone), isNotNull);
      }
      expect(RegistrationValidation.name('a' * 101, 'nombres'), isNotNull);
      expect(RegistrationValidation.email('invalid'), isNotNull);
      expect(RegistrationValidation.password('AnQu#2026!x'), isNull);
      for (final password in [
        'Aabb12!',
        'aabb12!!',
        'AABb12!!',
        'AAaa1!!!',
        'AAaa12!z',
        'AAaa12!! ',
      ]) {
        expect(RegistrationValidation.password(password), isNotNull);
      }
    },
  );

  test(
    'posts the contract once and reads the session directly from HTTP 201',
    () async {
      var calls = 0;
      final client = MockClient((message) async {
        calls++;
        expect(message.method, 'POST');
        expect(
          message.url.toString(),
          'https://ecomers-ciber-max-laravel.onrender.com/api/v1/auth/registro',
        );
        final body = jsonDecode(message.body) as Map;
        expect(body['nombres'], 'Ana');
        expect(body['tipo_documento'], 'DNI');
        expect(body['password_confirmation'], body['password']);
        expect(body['telefono'], '987654321');
        expect(body['acepta_terminos'], isTrue);
        expect(body['acepta_finalidades'], isFalse);
        expect(message.headers.containsKey('Authorization'), isFalse);
        return jsonResponse(sessionBody(), 201);
      });
      addTearDown(client.close);
      final session = await ApiAuthRepository(client: client).register(request);
      expect(calls, 1);
      expect(session.user.fullName, 'Ana Quispe Rojas');
      expect(
        session.authorizationHeaders['Authorization'],
        'Bearer test-registration-token',
      );
      expect(
        session.toJson().toString(),
        isNot(contains('server-hash-not-to-store')),
      );
      expect(session.toJson().toString(), isNot(contains(request.password)));
      // A Laravel resource may omit personal fields; the submitted data fills them.
      expect(
        AuthSession.fromJson({
          'token': 'test-token',
          'usuario': <String, dynamic>{},
        }, fallback: request).user.email,
        request.email,
      );
    },
  );

  test('422 keeps field errors; timeout and malformed success never retry the POST', () async {
    final client = MockClient(
      (_) async => jsonResponse({
        'message': 'Validación',
        'errors': {
          'email': ['Ya existe una cuenta con ese correo. Inicia sesión.'],
          'numero_documento': ['Ya existe una cuenta con este documento.'],
        },
      }, 422),
    );
    addTearDown(client.close);
    await expectLater(
      ApiAuthRepository(client: client).register(request),
      throwsA(
        isA<RegistrationFailure>().having(
          (error) => error.fields['email'],
          'email',
          contains('Ya existe'),
        ),
      ),
    );
    var calls = 0;
    final timeoutClient = MockClient((_) {
      calls++;
      return Completer<http.Response>().future;
    });
    addTearDown(timeoutClient.close);
    await expectLater(
      ApiAuthRepository(
        client: timeoutClient,
        timeout: const Duration(milliseconds: 10),
      ).register(request),
      throwsA(isA<RegistrationFailure>()),
    );
    expect(calls, 1);
    final malformed = MockClient(
      (_) async => jsonResponse({'usuario': {}}, 201),
    );
    addTearDown(malformed.close);
    await expectLater(
      ApiAuthRepository(client: malformed).register(request),
      throwsA(isA<RegistrationFailure>()),
    );
  });

  test(
    'secure storage restores the token and user but never a password',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = SecureSessionStorage();
      final session = AuthSession.fromJson(sessionBody());
      await storage.write(session);
      final restored = await storage.read();
      expect(restored!.token, session.token);
      expect(restored.user.accountKey, session.user.accountKey);
      final saved = (await storage.storage.readAll()).values.join();
      expect(saved, isNot(contains(request.password)));
      expect(saved, isNot(contains('server-hash-not-to-store')));
      await storage.clear();
      expect(await storage.read(), isNull);
    },
  );

  test('registration signs in, blocks duplicate submissions, restores and signs out', () async {
    final pending = Completer<http.Response>();
    var calls = 0;
    final client = MockClient((message) {
      calls++;
      if (message.method == 'GET') {
        return Future.value(
          jsonResponse({'data': sessionBody()['usuario']}, 200),
        );
      }
      if (message.url.path.endsWith('/logout')) {
        return Future.value(http.Response('', 204));
      }
      return pending.future;
    });
    addTearDown(client.close);
    final storage = MemorySessionStorage();
    final controller = AuthController(
      repository: ApiAuthRepository(client: client),
      storage: storage,
    );
    addTearDown(controller.dispose);
    final first = controller.register(request);
    await expectLater(
      controller.register(request),
      throwsA(isA<RegistrationFailure>()),
    );
    await Future<void>.delayed(Duration.zero);
    pending.complete(jsonResponse(sessionBody(), 201));
    await first;
    expect(calls, 2);
    expect(controller.isSignedIn, isTrue);
    final reopened = AuthController(
      repository: ApiAuthRepository(client: client),
      storage: storage,
    );
    addTearDown(reopened.dispose);
    await reopened.restore();
    expect(reopened.user!.fullName, 'Ana Quispe Rojas');
    expect(await reopened.signOut(), isTrue);
    expect(await storage.read(), isNull);
  });

  test(
    'storage failure after 201 keeps the account signed in and does not repost',
    () async {
      var calls = 0;
      final client = MockClient((message) async {
        calls++;
        if (message.method == 'GET') {
          return jsonResponse({'data': sessionBody()['usuario']}, 200);
        }
        if (message.url.path.endsWith('/logout')) return http.Response('', 204);
        return jsonResponse(sessionBody(), 201);
      });
      addTearDown(client.close);
      final storage = FailingStorage();
      final controller = AuthController(
        repository: ApiAuthRepository(client: client),
        storage: storage,
      );
      addTearDown(controller.dispose);
      await controller.register(request);
      expect(controller.isSignedIn, isTrue);
      expect(controller.notice, contains('No se pudo guardar'));
      await controller.register(request);
      expect(calls, 2);
      expect(await controller.signOut(), isTrue);
      expect(controller.isSignedIn, isFalse);
      expect(controller.notice, contains('No se pudo borrar'));
    },
  );

  test('different authenticated accounts do not share the guest order/address data', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final guest = PreferencesCustomerAccountRepository(preferences);
    final userA = PreferencesCustomerAccountRepository(
      preferences,
      accountKey: 'user-101',
    );
    final userB = PreferencesCustomerAccountRepository(
      preferences,
      accountKey: 'user-102',
    );
    await guest.save(CustomerAccount(sequence: 7));
    await userA.save(CustomerAccount(sequence: 12));
    expect(guest.load().sequence, 7);
    expect(userA.load().sequence, 12);
    expect(userB.load().sequence, 1);
  });
}
