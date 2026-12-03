import 'package:flutter/material.dart';
import 'package:cibermax_movil/app/app.dart';
import 'package:cibermax_movil/features/categories/domain/repositories/remote_category_repository.dart';

import 'demo_product_repository.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cibermax_movil/features/auth/data/repositories/api_auth_repository.dart';
import 'package:cibermax_movil/features/auth/domain/repositories/google_identity.dart';

class TestGoogleIdentity implements GoogleIdentity {
  @override
  Future<String?> authenticate() async => 'test-google-id-token';
  @override
  Future<void> signOut() async {}
}

Map<String, Object> testCustomer() => {
  'id_usuario': 1,
  'nombres': 'Jack',
  'apellidos': 'Perez',
  'email': 'jackdev2399@gmail.com',
  'telefono': '972657028',
  'tipo_documento': 'DNI',
  'numero_documento': '',
};

ApiAuthRepository testAuthRepository() => ApiAuthRepository(
  client: MockClient((request) async {
    if (request.url.path.endsWith('/logout')) return http.Response('', 204);
    final body = request.method == 'GET'
        ? {'data': testCustomer()}
        : {'token': 'test-only-token', 'usuario': testCustomer()};
    return http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }),
);

/// Explicit sample catalog for UI tests; the real app has no sample products.
class TestCatalogApp extends StatelessWidget {
  const TestCatalogApp({super.key, this.remoteCategories});
  final RemoteCategoryRepository? remoteCategories;

  @override
  Widget build(BuildContext context) => CibermaxApp(
    authRepository: testAuthRepository(),
    googleIdentity: TestGoogleIdentity(),
    productRepository: const DemoProductRepository(),
    remoteCategories: remoteCategories,
    productSubcategorySlugs: const {
      'multifuncionales': 'impresoras',
      'impresoras-wifi': 'impresoras',
    },
  );
}
