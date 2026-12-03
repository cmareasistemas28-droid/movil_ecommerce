import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/entities/auth_session.dart';
import '../../domain/repositories/session_storage.dart';

class SecureSessionStorage implements SessionStorage {
  const SecureSessionStorage({this.storage = const FlutterSecureStorage()});
  final FlutterSecureStorage storage;
  static const _key = 'cibermax.auth.session.v1';
  @override
  Future<AuthSession?> read() async {
    final value = await storage.read(key: _key);
    if (value == null) return null;
    return AuthSession.fromJson(
      Map<String, dynamic>.from(jsonDecode(value) as Map),
    );
  }

  @override
  Future<void> write(AuthSession session) =>
      storage.write(key: _key, value: jsonEncode(session.toJson()));
  @override
  Future<void> clear() => storage.delete(key: _key);
}
