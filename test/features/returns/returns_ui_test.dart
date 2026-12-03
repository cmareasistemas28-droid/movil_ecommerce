import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cibermax_movil/app/store/shop_controller.dart';
import 'package:cibermax_movil/app/store/shop_scope.dart';
import 'package:cibermax_movil/features/auth/presentation/providers/auth_scope.dart';
import 'package:cibermax_movil/features/home/presentation/pages/home_page.dart';
import 'package:cibermax_movil/features/orders/presentation/pages/order_detail_page.dart';
import 'package:cibermax_movil/features/returns/domain/entities/return_draft.dart';
import 'package:cibermax_movil/features/returns/presentation/pages/return_form_page.dart';
import 'package:cibermax_movil/features/returns/presentation/pages/return_process_page.dart';
import 'package:cibermax_movil/features/returns/presentation/pages/return_review_page.dart';
import 'package:cibermax_movil/features/returns/presentation/pages/returns_page.dart';
import 'package:cibermax_movil/features/returns/presentation/widgets/return_evidence_grid.dart';
import 'package:cibermax_movil/shared/widgets/account_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_catalog_app.dart';

const capture = bool.fromEnvironment('CAPTURE_RETURNS');
final boundary = GlobalKey();

class Picker implements ReturnEvidencePicker {
  Completer<ReturnEvidence?>? pending;
  final calls = <EvidenceSource>[];
  @override
  Future<ReturnEvidence?> pick(EvidenceSource source) async {
    calls.add(source);
    if (pending != null) return pending!.future;
    return ReturnEvidence(
      path: File('assets/images/printers/hp-315-1.jpg').absolute.path,
      name: 'Producto.jpg',
      bytes: 1024,
    );
  }
}

Future<({BuildContext root, ShopController shop})> start(
  WidgetTester tester, {
  bool signedIn = true,
  Size size = const Size(393, 852),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  if (capture) {
    await tester.runAsync(() async {
      final loader = FontLoader('Roboto');
      for (final name in ['roboto-regular.ttf', 'roboto-bold.ttf']) {
        loader.addFont(
          File(
            'C:/Users/jack_/develop/flutter/bin/cache/artifacts/material_fonts/$name',
          ).readAsBytes().then(ByteData.sublistView),
        );
      }
      await loader.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
    });
  }
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: const TestCatalogApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final root = tester.element(find.byType(HomePage));
  if (capture) {
    await tester.runAsync(
      () => precacheImage(
        ResizeImage(
          FileImage(File('assets/images/printers/hp-315-1.jpg').absolute),
          width: 320,
        ),
        root,
      ),
    );
  }
  final shop = ShopScope.of(root);
  if (signedIn) {
    await AuthScope.of(root).signInWithGoogle();
    await tester.pumpAndSettle();
  }
  return (root: root, shop: shop);
}

Future<String> order(ShopController shop) async {
  await shop.saveAddress(
    department: 'Junín',
    province: 'Huancayo',
    district: 'El Tambo',
    street: 'Dirección de prueba',
  );
  shop.add(shop.products.first, 2);
  return (await shop.placeOrder()).id;
}

Future<void> show(
  WidgetTester tester,
  BuildContext context,
  Widget page,
) async {
  unawaited(openShopPage(context, page));
  await tester.pumpAndSettle();
}

Future<void> reveal(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    final scroll = find.byType(Scrollable).first;
    tester.state<ScrollableState>(scroll).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: scroll,
      maxScrolls: 60,
    );
  }
  await Scrollable.ensureVisible(tester.element(finder.first), alignment: .5);
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await reveal(tester, finder);
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

Finder dropdown(String prefix) => find.byWidgetPredicate(
  (w) =>
      w is DropdownButtonFormField<String> && w.key.toString().contains(prefix),
);
Future<void> fill(WidgetTester tester, ShopController shop) async {
  await tap(tester, dropdown('return-product'));
  await tester.tap(find.text(shop.orders.first.lines.first.name).last);
  await tester.pumpAndSettle();
  await tap(tester, dropdown('return-reason'));
  await tester.tap(find.text('Producto defectuoso').last);
  await tester.pumpAndSettle();
  await reveal(tester, find.byKey(const Key('return-description')));
  await tester.enterText(
    find.byKey(const Key('return-description')),
    'El producto dejó de funcionar al encenderlo.',
  );
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> shot(WidgetTester tester, String name) async {
  if (!capture) return;
  await tester.pumpAndSettle();
  final box =
      boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final img = await box.toImage(pixelRatio: 2);
    try {
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      await File('design-review/returns-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      img.dispose();
    }
  });
}

void main() {
  testWidgets('guest access requires login and does not expose local orders', (
    tester,
  ) async {
    final app = await start(tester, signedIn: false);
    await show(tester, app.root, const ReturnsPage());
    expect(find.text('Inicia sesión para continuar'), findsOneWidget);
    expect(find.byKey(const Key('new-return')), findsNothing);
  });
  testWidgets(
    'profile menu opens returns and the guide shows the proposed customer journey',
    (tester) async {
      final app = await start(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Perfil'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Devoluciones'));
      expect(find.byType(ReturnsPage), findsOneWidget);
      await shot(tester, 'empty');
      await tap(tester, find.text('¿Cómo funciona?'));
      expect(find.byType(ReturnProcessPage), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      await shot(tester, 'process');
      expect(app.shop.returnDrafts!.drafts, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('order detail prefills order and required inputs stop review', (
    tester,
  ) async {
    final app = await start(tester);
    final id = await order(app.shop);
    await show(tester, app.root, OrderDetailPage(orderId: id));
    await tap(tester, find.byKey(const Key('order-request-return')));
    expect(find.byType(ReturnFormPage), findsOneWidget);
    expect(find.textContaining('Pedido $id'), findsWidgets);
    await tap(tester, find.byKey(const Key('review-return')));
    expect(find.byType(ReturnReviewPage), findsNothing);
    await reveal(tester, find.text('Selecciona el producto.'));
    expect(find.text('Selecciona el producto.'), findsOneWidget);
    expect(app.shop.returnDrafts!.drafts, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'local evidence preview can be removed and draft save never sends an RMA',
    (tester) async {
      final app = await start(tester);
      final id = await order(app.shop);
      final picker = Picker();
      await show(tester, app.root, ReturnFormPage(orderId: id, picker: picker));
      await shot(tester, 'form');
      await fill(tester, app.shop);
      await tap(tester, find.byTooltip('Aumentar cantidad'));
      final beforeOrders = app.shop.orders.length,
          beforeNotices = app.shop.notifications.length;
      await tap(tester, find.text('Galería'));
      expect(picker.calls, [EvidenceSource.gallery]);
      expect(
        tester
            .widget<ReturnEvidenceGrid>(find.byType(ReturnEvidenceGrid))
            .files,
        hasLength(1),
      );
      await shot(tester, 'evidence');
      await tap(tester, find.text('Quitar'));
      expect(
        tester
            .widget<ReturnEvidenceGrid>(find.byType(ReturnEvidenceGrid))
            .files,
        isEmpty,
      );
      await tap(tester, find.text('Galería'));
      await tap(tester, find.byKey(const Key('review-return')));
      expect(find.byType(ReturnReviewPage), findsOneWidget);
      await shot(tester, 'review');
      await reveal(tester, find.text('Enviar solicitud'));
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Enviar solicitud'),
            )
            .onPressed,
        isNull,
      );
      await tap(tester, find.byKey(const Key('save-return-draft')));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(app.shop.returnDrafts!.drafts, hasLength(1));
      final draft = app.shop.returnDrafts!.drafts.single;
      expect(draft.quantity, 2);
      expect(draft.evidence, hasLength(1));
      expect(app.shop.orders.length, beforeOrders);
      expect(app.shop.notifications.length, beforeNotices);
      await show(tester, app.root, const ReturnsPage());
      await shot(tester, 'drafts');
      await tap(tester, find.text('Ver detalle'));
      expect(find.text('Borrador · sin enviar'), findsOneWidget);
      await shot(tester, 'detail');
      final version = app.shop.returnDrafts!.sessionVersion;
      await AuthScope.of(app.root).signOut();
      await tester.pumpAndSettle();
      expect(app.shop.returnDrafts!.drafts, isEmpty);
      expect(
        () => app.shop.returnDrafts!.save(draft, sessionVersion: version),
        throwsStateError,
      );
      expect(find.text('Borrador no disponible'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('picker result arriving after sign out is discarded', (
    tester,
  ) async {
    final app = await start(tester);
    final id = await order(app.shop);
    final picker = Picker()..pending = Completer<ReturnEvidence?>();
    await show(tester, app.root, ReturnFormPage(orderId: id, picker: picker));
    await reveal(tester, find.text('Cámara'));
    await tester.tap(find.text('Cámara'));
    await tester.pump();
    await AuthScope.of(app.root).signOut();
    await tester.pumpAndSettle();
    picker.pending!.complete(
      const ReturnEvidence(path: 'unused', name: 'No guardar.jpg', bytes: 10),
    );
    await tester.pumpAndSettle();
    expect(find.text('No guardar.jpg'), findsNothing);
    expect(app.shop.returnDrafts!.drafts, isEmpty);
    expect(tester.takeException(), isNull);
  });
  for (final scale in [1.0, 2.0]) {
    testWidgets('returns pages fit narrow screens at scale $scale', (
      tester,
    ) async {
      final app = await start(tester, size: const Size(320, 740), scale: scale);
      final id = await order(app.shop);
      for (final page in [
        const ReturnsPage(),
        ReturnFormPage(orderId: id),
        const ReturnProcessPage(),
      ]) {
        await show(tester, app.root, page);
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -800));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        Navigator.of(app.root).pop();
        await tester.pumpAndSettle();
      }
    });
  }
}
