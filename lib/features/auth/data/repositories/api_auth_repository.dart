import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/entities/auth_session.dart';
import '../../domain/entities/google_auth_result.dart';
import '../../domain/entities/registration_request.dart';
import '../../domain/entities/registration_failure.dart';
import '../../domain/repositories/auth_repository.dart';

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository({
    this.client,
    Uri? endpoint,
    this.timeout = const Duration(seconds: 75),
  }) : endpoint =
           endpoint ??
           Uri.parse(
             'https://ecomers-ciber-max-laravel.onrender.com/api/v1/auth/registro',
           );
  final http.Client? client;
  final Uri endpoint;
  final Duration timeout;

  Future<Map<String, dynamic>> _request(
    String path, {
    String method = 'POST',
    Map<String, Object?>? payload,
    String? token,
  }) async {
    final transport = client ?? http.Client();
    try {
      final request = http.Request(method, endpoint.resolve(path));
      request.headers.addAll({
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      });
      if (payload != null) request.body = jsonEncode(payload);
      final response = await (() async => http.Response.fromStream(
        await transport.send(request),
      ))().timeout(timeout);
      Map<String, dynamic> body = {};
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) body = decoded;
      } on FormatException {
        /* A proxy may return a non-JSON error. */
      }
      if (response.statusCode >= 200 && response.statusCode < 300) return body;
      final fields = <String, String>{};
      final errors = body['errors'];
      if (errors is Map<String, dynamic>) {
        for (final entry in errors.entries) {
          if (entry.value is List &&
              (entry.value as List).isNotEmpty &&
              (entry.value as List).first is String) {
            fields[entry.key] = (entry.value as List).first as String;
          } else if (entry.value is String) {
            fields[entry.key] = entry.value as String;
          }
        }
      }
      throw RegistrationFailure(
        body['message'] is String
            ? body['message'] as String
            : response.statusCode == 429
            ? 'Demasiados intentos. Espera un minuto.'
            : 'No se pudo completar la solicitud. Inténtalo de nuevo.',
        fields: fields,
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      throw const RegistrationFailure(
        'La tienda está tardando en responder. No se pudo confirmar la solicitud. Inténtalo de nuevo en un momento.',
      );
    } on http.ClientException {
      throw const RegistrationFailure(
        'No se pudo conectar con la tienda. Revisa tu conexión.',
      );
    } finally {
      if (client == null) transport.close();
    }
  }

  AuthSession _session(
    Map<String, dynamic> body, {
    RegistrationRequest? fallback,
  }) {
    try {
      return AuthSession.fromJson(body, fallback: fallback);
    } on FormatException {
      throw const RegistrationFailure(
        'La solicitud pudo haberse completado, pero no se pudo confirmar el inicio de sesión.',
      );
    }
  }

  @override
  Future<AuthSession> register(RegistrationRequest request) async => _session(
    await _request('registro', payload: request.toJson()),
    fallback: request,
  );
  @override
  Future<AuthSession> login(String email, String password) async => _session(
    await _request(
      'login',
      payload: {
        'usuario': email.trim(),
        'password': password,
        'device_name': 'Ciber-Max móvil',
      },
    ),
  );
  @override
  Future<GoogleAuthResult> google(String idToken) async {
    final body = await _request(
      'google',
      payload: {'id_token': idToken, 'device_name': 'Ciber-Max móvil'},
    );
    if (body['token'] != null) return GoogleAuthResult.signedIn(_session(body));
    try {
      return GoogleAuthResult.registrationRequired(
        GoogleRegistration.fromJson(body['data'] as Map<String, dynamic>),
      );
    } catch (_) {
      throw const RegistrationFailure(
        'No se pudo confirmar el acceso con Google. Inténtalo de nuevo.',
      );
    }
  }

  @override
  Future<AuthSession> completeGoogleRegistration(
    GoogleRegistration registration,
    RegistrationRequest request,
  ) async {
    final payload = request.toJson()
      ..remove('email')
      ..remove('password')
      ..remove('password_confirmation');
    payload['registro_token'] = registration.token;
    return _session(await _request('google/registro', payload: payload));
  }

  @override
  Future<AuthUser> profile(String token) async {
    final body = await _request('perfil', method: 'GET', token: token);
    try {
      return AuthUser.fromJson(body['data'] as Map<String, dynamic>);
    } catch (_) {
      throw const RegistrationFailure(
        'No se pudo cargar tu perfil. Inténtalo de nuevo.',
      );
    }
  }

  @override
  Future<void> logout(String token) async {
    await _request('logout', token: token);
  }

  @override
  Future<String> recoverPassword(String email) async {
    final body = await _request('recuperar', payload: {'email': email.trim()});
    if (body['message'] is! String) {
      throw const RegistrationFailure(
        'No se pudo confirmar el envío del enlace.',
      );
    }
    return body['message'] as String;
  }
}
