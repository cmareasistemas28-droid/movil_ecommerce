import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cibermax_movil/app/theme/app_theme.dart';
import 'package:cibermax_movil/features/auth/domain/repositories/session_storage.dart';
import 'package:cibermax_movil/features/auth/presentation/pages/registration_page.dart';
import 'package:cibermax_movil/features/auth/presentation/pages/login_page.dart';
import 'package:cibermax_movil/features/auth/domain/entities/google_auth_result.dart';
import 'package:cibermax_movil/features/auth/presentation/providers/auth_controller.dart';
import 'package:cibermax_movil/features/auth/presentation/providers/auth_scope.dart';

void main() {
  testWidgets('capture the registration layout', (tester) async {
    final oldShadows = debugDisableShadows;
    debugDisableShadows = false;
    final auth = AuthController(storage: MemorySessionStorage());
    try {
      await auth.restore();
      await tester.runAsync(() async {
        const dir = String.fromEnvironment('FONT_DIR');
        final font = FontLoader('Roboto');
        for (final name in ['roboto-regular.ttf', 'roboto-bold.ttf']) {
          font.addFont(
            File('$dir/$name').readAsBytes().then(ByteData.sublistView),
          );
        }
        await font.load();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      });
      const ratio = 738 / 393;
      tester.view.physicalSize = const Size(738, 1600);
      tester.view.devicePixelRatio = ratio;
      tester.view.padding = const FakeViewPadding(
        top: 24 * ratio,
        bottom: 24 * ratio,
      );
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetPadding();
      });
      final boundary = GlobalKey();
      Widget app({bool dark = false, Widget page = const RegistrationPage()}) =>
          AuthScope(
            controller: auth,
            child: MaterialApp(
              theme: AppTheme.reference(dark: dark),
              scrollBehavior: const MaterialScrollBehavior().copyWith(
                overscroll: false,
                physics: const ClampingScrollPhysics(),
              ),
              home: RepaintBoundary(key: boundary, child: page),
            ),
          );
      Future<void> capture(String name) async {
        await tester.pumpAndSettle();
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final photo = await render.toImage(pixelRatio: ratio);
          final data = await photo.toByteData(format: ui.ImageByteFormat.png);
          await File('design-review/$name.png')
              .writeAsBytes(data!.buffer.asUint8List());
          photo.dispose();
        });
      }

      await tester.pumpWidget(app());
      await capture('registration');
      final scroll = Scrollable.ensureVisible(
        tester.element(find.byKey(const ValueKey('registration-password'))),
        alignment: .1,
      );
      await tester.pumpAndSettle();
      await scroll;
      await capture('registration-security');
      await tester.pumpWidget(app(dark: true));
      await tester.pumpAndSettle();
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await capture('registration-dark');
      await tester.pumpWidget(app(page: const LoginPage()));
      await capture('login');
      await tester.pumpWidget(app(page: const LoginPage(recovery: true)));
      await capture('password-recovery');
      await tester.pumpWidget(
        app(
          page: const RegistrationPage(
            googleRegistration: GoogleRegistration(
              token: 'capture-only',
              email: 'ana@example.test',
              firstNames: 'Ana',
              lastNames: 'Quispe Rojas',
            ),
          ),
        ),
      );
      await capture('google-registration');
      expect(tester.takeException(), isNull);
    } finally {
      debugDisableShadows = oldShadows;
      auth.dispose();
    }
  }, skip: !const bool.fromEnvironment('CAPTURE_REGISTRATION'));
}
