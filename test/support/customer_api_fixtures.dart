import 'dart:async';
import 'dart:convert';

import 'package:cibermax_movil/features/auth/data/repositories/api_auth_repository.dart';
import 'package:cibermax_movil/features/auth/domain/repositories/session_storage.dart';
import 'package:cibermax_movil/features/auth/presentation/providers/auth_controller.dart';
import 'package:cibermax_movil/features/customer/data/api_customer_repository.dart';
import 'package:cibermax_movil/features/customer/domain/customer_models.dart';
import 'package:cibermax_movil/features/customer/presentation/customer_controller.dart';
import 'package:cibermax_movil/features/products/domain/entities/product.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Entirely synthetic fixtures. Every transport is a MockClient and every URI
// uses a reserved .test domain, including authentication and account switching.
final customerApiBase = Uri.parse('https://customer.example.test/api/v1/');
const customerToken = 'fixture-token-101';

Map<String, Object?> customerSessionBody({int userId = 101}) => {
  'token': 'fixture-token-$userId',
  'token_type': 'Bearer',
  'usuario': {
    'id_usuario': userId,
    'nombres': 'Cliente $userId',
    'apellidos': 'Prueba',
    'email': 'user$userId@example.test',
    'telefono': '900000001',
    'tipo_documento': 'DNI',
    'numero_documento': '00000001',
  },
};

http.Response customerJson(
  Object? body, {
  int status = 200,
  Map<String, String> headers = const {},
}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8', ...headers},
);

Map<String, Object?> customerPage(
  List<Object?> items, {
  String? next,
  int? total,
}) => {
  'data': items,
  'links': {'next': next},
  'meta': {'total': total ?? items.length},
};

Product customerProduct({String id = '7', String? slug = 'producto-prueba'}) =>
    Product(
      id: id,
      slug: slug,
      name: 'Producto de prueba',
      subcategoryId: '3',
      priceCents: 85000,
      rating: 0,
      description: 'Producto sintético',
      specifications: const {},
      art: '',
    );

Map<String, Object?> customerProductJson({
  int id = 7,
  Object price = '850.00',
  Object? previousPrice,
}) => {
  'id_producto': id,
  'slug': 'producto-prueba',
  'nombre': 'Producto de prueba',
  'id_subcategoria': 3,
  'precio': price,
  'precio_anterior': previousPrice,
  'stock': 5,
  'descripcion': 'Producto sintético',
  'imagen': 'https://images.example.test/main.jpg',
  'imagenes': [
    'https://images.example.test/main.jpg',
    {'url': 'https://images.example.test/detail.jpg'},
  ],
  'especificaciones': {'Conexión': 'WiFi', 'Garantía': 12},
};

Map<String, Object?> customerAddressJson({
  int id = 11,
  bool primary = true,
  bool coverage = true,
  Object? shipping = '8.50',
}) => {
  'id_direccion_envio': id,
  'direccion': 'Av. Prueba 123',
  'ubigeo': '120101',
  'distrito': 'Huancayo',
  'referencia': 'Puerta azul',
  'nombre_contacto': 'Contacto de prueba',
  'telefono_contacto': '900000001',
  'es_principal': primary,
  'con_cobertura': coverage,
  'costo_envio': shipping,
  'plazo_entrega': '24 horas',
};

const customerAddressInput = AddressInput(
  street: '  Av. Prueba 123  ',
  ubigeo: '120101',
  contactName: '  Contacto de prueba  ',
  contactPhone: '  900000001  ',
  reference: '  Puerta azul  ',
);

Map<String, Object?> customerReviewJson({
  int id = 91,
  int productId = 7,
  int rating = 5,
  String comment = 'Excelente producto de prueba',
  bool active = true,
}) => {
  'id_resena': id,
  'valoracion': rating,
  'comentario': comment,
  'cliente': 'Cliente de prueba',
  'created_at': '2026-11-01T12:00:00Z',
  'updated_at': '2026-11-02T12:00:00Z',
  'producto': {
    'id_producto': productId,
    'nombre': 'Producto de prueba',
    'slug': 'producto-prueba',
    'imagen': 'https://images.example.test/main.jpg',
    'activo': active,
  },
};

Map<String, Object?> customerDetailsJson({
  String state = 'puede',
  Map<String, Object?>? mine,
  Map<String, Object?>? product,
}) => {
  'data': {
    'producto': product ?? customerProductJson(),
    'resenas': {
      'estado': state,
      'cantidad': mine == null ? 0 : 1,
      'promedio': mine == null ? null : 5,
      'distribucion': {
        '5': mine == null ? 0 : 1,
        '4': 0,
        '3': 0,
        '2': 0,
        '1': 0,
      },
      'mia': mine,
    },
  },
};

typedef CustomerResponse = FutureOr<http.Response?> Function(http.Request);

class CustomerHarness {
  CustomerHarness._();

  final requests = <http.Request>[];
  final authRequests = <http.Request>[];
  final storage = MemorySessionStorage();
  late final MockClient client;
  late final MockClient authClient;
  late final AuthController auth;
  late final CustomerController controller;
  bool _disposed = false;

  static Future<CustomerHarness> create({
    CustomerResponse? respond,
    bool signedIn = true,
  }) async {
    final harness = CustomerHarness._();
    harness.authClient = MockClient((request) async {
      harness.authRequests.add(request);
      if (request.url.path.endsWith('/login')) {
        final body = jsonDecode(request.body) as Map;
        final id = body['usuario'] == 'user102@example.test' ? 102 : 101;
        return customerJson(customerSessionBody(userId: id));
      }
      if (request.url.path.endsWith('/perfil')) {
        final id =
            request.headers['Authorization'] == 'Bearer fixture-token-102'
            ? 102
            : 101;
        return customerJson({
          'data': customerSessionBody(userId: id)['usuario'],
        });
      }
      if (request.url.path.endsWith('/logout')) return http.Response('', 204);
      throw StateError('Unexpected mocked auth request: ${request.url}');
    });
    harness.auth = AuthController(
      repository: ApiAuthRepository(
        client: harness.authClient,
        endpoint: customerApiBase.resolve('auth/registro'),
      ),
      storage: harness.storage,
    );
    await harness.auth.restore();
    harness.client = MockClient((request) async {
      harness.requests.add(request);
      final response = await respond?.call(request);
      if (response != null) return response;
      if (request.method == 'GET') {
        switch (request.url.path) {
          case '/api/v1/cliente/direcciones':
            return customerJson({
              'data': [customerAddressJson()],
            });
          case '/api/v1/cliente/favoritos':
            return customerJson(customerPage([customerProductJson()]));
          case '/api/v1/cliente/resenas':
            return customerJson(customerPage([customerReviewJson()]));
          case '/api/v1/tienda/productos/producto-prueba':
            return customerJson(customerDetailsJson());
          case '/api/v1/tienda/productos/producto-prueba/resenas':
            return customerJson(customerPage([customerReviewJson()]));
          case '/api/v1/tienda':
            return customerJson({
              'data': {
                'tarifas_envio': [
                  {
                    'ubigeo': '120101',
                    'distrito': 'Huancayo',
                    'costo': '8.50',
                    'plazo': '24 horas',
                  },
                ],
              },
            });
        }
      }
      throw StateError(
        'Unexpected mocked customer request: ${request.method} ${request.url}',
      );
    });
    harness.controller = CustomerController(
      auth: harness.auth,
      repository: ApiCustomerRepository(
        client: harness.client,
        base: customerApiBase,
      ),
    );
    if (signedIn) await harness.signIn();
    return harness;
  }

  Future<void> signIn({int userId = 101, bool waitForData = true}) async {
    await auth.login('user$userId@example.test', 'fixture-password-only');
    if (waitForData) await controller.refreshAll();
  }

  void disposeController() {
    if (_disposed) return;
    _disposed = true;
    controller.dispose();
  }

  void dispose() {
    disposeController();
    auth.dispose();
    client.close();
    authClient.close();
  }
}
