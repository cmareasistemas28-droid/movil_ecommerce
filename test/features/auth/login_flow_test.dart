import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cibermax_movil/app/app.dart';
import 'package:cibermax_movil/features/auth/data/repositories/api_auth_repository.dart';
import 'package:cibermax_movil/features/auth/presentation/pages/login_page.dart';
import 'package:cibermax_movil/features/auth/presentation/pages/registration_page.dart';

import 'registration_flow_test.dart'
    show successBody, response, tapVisible, enter;
import 'session_flow_test.dart' show GoogleIdentityStub, challengeBody;

Future<void> openGuest(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(NavigationDestination, 'Perfil'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Google waits for the API profile instead of entering a preview',
    (tester) async {
      final pending = Completer<http.Response>();
      final client = MockClient(
        (request) async => request.method == 'GET'
            ? pending.future
            : response(successBody(), 200),
      );
      addTearDown(client.close);
      await tester.pumpWidget(
        CibermaxApp(
          authRepository: ApiAuthRepository(client: client),
          googleIdentity: GoogleIdentityStub(),
        ),
      );
      await openGuest(tester);
      await tester.tap(find.text('Continuar con Google'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Verificando tu sesión…'), findsOneWidget);
      expect(find.text('Ana Quispe Rojas'), findsNothing);
      expect(find.text('Jack Perez'), findsNothing);
      pending.complete(response({'data': successBody()['usuario']}, 200));
      await tester.pumpAndSettle();
      expect(find.text('Ana Quispe Rojas'), findsOneWidget);
      expect(find.text('Mi cuenta'), findsOneWidget);
    },
  );

  testWidgets(
    'first Google access prefills locked email and submits only completion fields',
    (tester) async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/google')) {
          return response(challengeBody(), 200);
        }
        if (request.url.path.endsWith('/google/registro')) {
          final body = jsonDecode(request.body) as Map;
          expect(body.containsKey('email'), isFalse);
          expect(body.containsKey('password'), isFalse);
          expect(body['registro_token'], 'short-lived-registration-token');
          return response(successBody(), 201);
        }
        return response({'data': successBody()['usuario']}, 200);
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        CibermaxApp(
          authRepository: ApiAuthRepository(client: client),
          googleIdentity: GoogleIdentityStub(),
        ),
      );
      await openGuest(tester);
      await tapVisible(tester, find.text('Continuar con Google'));
      expect(find.byType(RegistrationPage), findsOneWidget);
      expect(find.byKey(const Key('registration-password')), findsNothing);
      final email = tester.widget<TextFormField>(
        find.byKey(const Key('registration-email')),
      );
      expect(email.controller!.text, 'ana@example.test');
      final emailInput = find.descendant(
        of: find.byKey(const Key('registration-email')),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(emailInput).readOnly, isTrue);
      expect(find.text('Mi cuenta'), findsNothing);
      await enter(tester, 'numero_documento', '45678912');
      await enter(tester, 'telefono', '987654321');
      await tapVisible(tester, find.byKey(const Key('registration-terms')));
      await tapVisible(tester, find.byKey(const Key('registration-submit')));
      expect(find.byType(RegistrationPage), findsNothing);
      expect(find.text('Ana Quispe Rojas'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'expired Google registration returns to guest and offers a fresh chooser',
    (tester) async {
      var attempts = 0;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/google')) {
          attempts++;
          return response(challengeBody(), 200);
        }
        return response({
          'message': 'Registro vencido.',
          'errors': {
            'registro_token': [
              'El registro con Google venció. Vuelve a iniciar sesión con Google.',
            ],
          },
        }, 422);
      });
      addTearDown(client.close);
      final google = GoogleIdentityStub();
      await tester.pumpWidget(
        CibermaxApp(
          authRepository: ApiAuthRepository(client: client),
          googleIdentity: google,
        ),
      );
      await openGuest(tester);
      await tapVisible(tester, find.text('Continuar con Google'));
      await enter(tester, 'numero_documento', '45678912');
      await enter(tester, 'telefono', '987654321');
      await tapVisible(tester, find.byKey(const Key('registration-terms')));
      await tapVisible(tester, find.byKey(const Key('registration-submit')));
      expect(find.byType(RegistrationPage), findsNothing);
      expect(find.text('Mi cuenta'), findsNothing);
      await tapVisible(tester, find.text('Continuar con Google'));
      expect(attempts, 2);
      expect(google.authentications, 2);
      expect(find.byType(RegistrationPage), findsOneWidget);
    },
  );

  testWidgets(
    'login shows credential errors, recovery uses API message, and valid login loads menu',
    (tester) async {
      var attempts = 0;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/recuperar')) {
          expect(jsonDecode(request.body), {'email': 'ana@example.test'});
          return response({
            'message': 'Si el correo está registrado, te llegará un enlace.',
          }, 200);
        }
        if (request.method == 'GET') {
          return response({'data': successBody()['usuario']}, 200);
        }
        if (++attempts == 1) {
          return response({
            'message': 'Las credenciales no son correctas.',
            'errors': {
              'usuario': ['Las credenciales no son correctas.'],
            },
          }, 422);
        }
        return response(successBody(), 200);
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        CibermaxApp(authRepository: ApiAuthRepository(client: client)),
      );
      await openGuest(tester);
      await tapVisible(tester, find.text('Iniciar sesión con correo'));
      await tester.enterText(
        find.byKey(const Key('login-email')),
        'ana@example.test',
      );
      await tester.enterText(find.byKey(const Key('login-password')), 'wrong');
      await tester.tap(find.byKey(const Key('login-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Las credenciales no son correctas.'), findsWidgets);
      expect(find.text('Mi cuenta'), findsNothing);
      await tapVisible(tester, find.text('Olvidé mi contraseña'));
      await tester.enterText(
        find.byKey(const Key('login-email')).last,
        'ana@example.test',
      );
      await tapVisible(tester, find.byKey(const Key('login-submit')).last);
      expect(find.byKey(const Key('recovery-success')), findsOneWidget);
      await tapVisible(tester, find.text('Volver a iniciar sesión'));
      await tester.enterText(
        find.byKey(const Key('login-email')),
        'ana@example.test',
      );
      await tester.enterText(
        find.byKey(const Key('login-password')),
        'valid-existing-password',
      );
      await tapVisible(tester, find.byKey(const Key('login-submit')));
      expect(find.byType(LoginPage), findsNothing);
      expect(find.text('Ana Quispe Rojas'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
