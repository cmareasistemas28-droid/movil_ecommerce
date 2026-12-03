import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cibermax_movil/app/app.dart';
import 'package:cibermax_movil/app/theme/app_theme.dart';
import 'package:cibermax_movil/app/store/customer_account.dart';
import 'package:cibermax_movil/app/store/shop_scope.dart';
import 'package:cibermax_movil/features/home/presentation/pages/home_page.dart';
import 'package:cibermax_movil/features/addresses/domain/entities/customer_address.dart';
import 'package:cibermax_movil/features/auth/data/repositories/api_auth_repository.dart';
import 'package:cibermax_movil/features/auth/domain/entities/auth_session.dart';
import 'package:cibermax_movil/features/auth/domain/repositories/session_storage.dart';
import 'package:cibermax_movil/features/auth/presentation/pages/registration_page.dart';
import 'package:cibermax_movil/features/auth/presentation/providers/auth_controller.dart';
import 'package:cibermax_movil/features/auth/presentation/providers/auth_scope.dart';
import 'package:cibermax_movil/features/profile/presentation/pages/profile_page.dart';
import 'package:cibermax_movil/features/profile/presentation/widgets/customer_drawer.dart';

Map<String, Object> successBody() => {
  'token': 'test-token',
  'token_type': 'Bearer',
  'usuario': {
    'id': 101,
    'nombres': 'Ana',
    'apellidos': 'Quispe Rojas',
    'email': 'ana@example.test',
    'telefono': '987654321',
    'tipo_documento': 'DNI',
    'numero_documento': '45678912',
  },
};
http.Response response(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder.first), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String field, String value) async {
  final finder = find.byKey(ValueKey('registration-$field'));
  await Scrollable.ensureVisible(tester.element(finder), alignment: .4);
  await tester.pumpAndSettle();
  await tester.enterText(finder, value);
  await tester.pump();
}

Future<void> fillValid(WidgetTester tester) async {
  for (final field in {
    'nombres': 'Ana',
    'apellidos': 'Quispe Rojas',
    'numero_documento': '45678912',
    'telefono': '987654321',
    'email': 'ana@example.test',
    'password': 'AnQu#2026!x',
    'password_confirmation': 'AnQu#2026!x',
  }.entries) {
    await enter(tester, field.key, field.value);
  }
  await tapVisible(tester, find.byKey(const Key('registration-terms')));
}

Future<void> openRegistration(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(NavigationDestination, 'Perfil'));
  await tester.pumpAndSettle();
  await tapVisible(tester, find.text('Crear cuenta'));
  expect(find.byType(RegistrationPage), findsOneWidget);
}

void main() {
  testWidgets(
    'successful registration opens the real customer menu and persists its session',
    (tester) async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        if (request.url.path.endsWith('/perfil')) {
          expect(request.method, 'GET');
          expect(request.headers['Authorization'], 'Bearer test-token');
          return response({'data': successBody()['usuario']}, 200);
        }
        if (request.url.path.endsWith('/logout')) return http.Response('', 204);
        expect(request.method, 'POST');
        final body = jsonDecode(request.body) as Map;
        expect(body['acepta_terminos'], isTrue);
        expect(body['acepta_finalidades'], isFalse);
        return response(successBody(), 201);
      });
      addTearDown(client.close);
      final storage = MemorySessionStorage();
      final guest = MemoryCustomerAccountRepository();
      final registeredAccount = MemoryCustomerAccountRepository();
      await guest.save(
        CustomerAccount(
          addresses: [
            const CustomerAddress(
              id: 'guest-address',
              department: 'Junín',
              province: 'Huancayo',
              district: 'El Tambo',
              street: 'Dirección invitada',
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        CibermaxApp(
          authRepository: ApiAuthRepository(client: client),
          sessionStorage: storage,
          accountRepository: guest,
          accountRepositoryForUser: (user) =>
              user == null ? guest : registeredAccount,
        ),
      );
      await tester.pumpAndSettle();
      final shop = ShopScope.of(tester.element(find.byType(HomePage)));
      expect(shop.addresses.length, 1);
      await openRegistration(tester);
      await fillValid(tester);
      await tapVisible(tester, find.byKey(const Key('registration-submit')));
      expect(calls, 2);
      expect(find.byType(RegistrationPage), findsNothing);
      expect(find.byType(CustomerDrawer), findsOneWidget);
      expect(find.text('Ana Quispe Rojas'), findsOneWidget);
      expect(find.text('Jack Perez'), findsNothing);
      expect((await storage.read())!.user.email, 'ana@example.test');
      expect(shop.addresses, isEmpty);
      expect(guest.load().addresses.length, 1);
      await tapVisible(tester, find.text('Mi perfil'));
      expect(
        tester.widget<ProfilePage>(find.byType(ProfilePage)).user!.firstNames,
        'Ana',
      );
      final email = find.text('ana@example.test');
      await tester.scrollUntilVisible(
        email,
        250,
        scrollable: find
            .descendant(
              of: find.byType(ProfilePage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapVisible(tester, email);
      expect(find.byType(TextField), findsNothing);
      final logout = find.text('Cerrar sesión');
      await tester.scrollUntilVisible(
        logout,
        250,
        scrollable: find
            .descendant(
              of: find.byType(ProfilePage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapVisible(tester, logout);
      expect(await storage.read(), isNull);
      expect(shop.addresses.length, 1);
      expect(find.text('Ana Quispe Rojas'), findsNothing);
      expect(calls, 3);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'restored session verifies the token and loads the current profile',
    (tester) async {
      final storage = MemorySessionStorage();
      await storage.write(AuthSession.fromJson(successBody()));
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        expect(request.method, 'GET');
        expect(request.url.path.endsWith('/perfil'), isTrue);
        return response({'data': successBody()['usuario']}, 200);
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        CibermaxApp(
          authRepository: ApiAuthRepository(client: client),
          sessionStorage: storage,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Perfil'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Quispe Rojas'), findsOneWidget);
      expect(find.text('Crear cuenta'), findsNothing);
      expect(requests, 1);
    },
  );

  testWidgets(
    'validation blocks invalid data and 422 highlights the matching field without losing input',
    (tester) async {
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        if (requests > 1) return response({}, 503);
        return response({
          'errors': {
            'email': ['Ya existe una cuenta con ese correo. Inicia sesión.'],
          },
        }, 422);
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        CibermaxApp(authRepository: ApiAuthRepository(client: client)),
      );
      await tester.pumpAndSettle();
      await openRegistration(tester);
      await tapVisible(tester, find.byKey(const Key('registration-submit')));
      expect(requests, 0);
      expect(find.text('Ingresa tus nombres.'), findsOneWidget);
      await fillValid(tester);
      await tapVisible(tester, find.byKey(const Key('registration-submit')));
      expect(requests, 1);
      expect(
        find.text('Ya existe una cuenta con ese correo. Inicia sesión.'),
        findsOneWidget,
      );
      final name = tester.widget<TextFormField>(
        find.byKey(const ValueKey('registration-nombres')),
      );
      expect(name.controller!.text, 'Ana');
      expect(
        AuthScope.of(tester.element(find.byType(RegistrationPage))).isSignedIn,
        isFalse,
      );
      await enter(tester, 'email', 'ana.changed@example.test');
      await tester.pumpAndSettle();
      expect(
        find.text('Ya existe una cuenta con ese correo. Inicia sesión.'),
        findsNothing,
      );
      await tapVisible(tester, find.byKey(const Key('registration-submit')));
      expect(requests, 2);
      expect(
        find.byKey(const Key('registration-message')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pending POST disables repeat submission and successful 201 exits once',
    (tester) async {
      var calls = 0;
      final pending = Completer<http.Response>();
      final client = MockClient((request) {
        calls++;
        if (request.method == 'GET') {
          return Future.value(
            response({'data': successBody()['usuario']}, 200),
          );
        }
        return pending.future;
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        CibermaxApp(authRepository: ApiAuthRepository(client: client)),
      );
      await tester.pumpAndSettle();
      await openRegistration(tester);
      await fillValid(tester);
      final submit = find.byKey(const Key('registration-submit'));
      await Scrollable.ensureVisible(tester.element(submit), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pump();
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.tap(submit);
      await tester.pump();
      expect(calls, 1);
      pending.complete(response(successBody(), 201));
      await tester.pumpAndSettle();
      expect(find.text('Ana Quispe Rojas'), findsOneWidget);
      expect(calls, 2);
    },
  );

  for (final size in [const Size(375, 812), const Size(812, 375)]) {
    testWidgets(
      'registration fits $size with large text and keyboard safe area',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
        });
        final controller = AuthController(storage: MemorySessionStorage());
        addTearDown(controller.dispose);
        await controller.restore();
        await tester.pumpWidget(
          AuthScope(
            controller: controller,
            child: MaterialApp(
              theme: AppTheme.reference(dark: size.width > size.height),
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: const TextScaler.linear(2),
                  viewInsets: const EdgeInsets.only(bottom: 180),
                ),
                child: const RegistrationPage(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tapVisible(tester, find.byKey(const Key('registration-submit')));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
