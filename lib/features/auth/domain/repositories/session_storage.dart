import '../entities/auth_session.dart';

abstract interface class SessionStorage {
  Future<AuthSession?> read();
  Future<void> write(AuthSession session);
  Future<void> clear();
}

class MemorySessionStorage implements SessionStorage {
  AuthSession? _session;
  @override
  Future<AuthSession?> read() async => _session;
  @override
  Future<void> write(AuthSession session) async => _session = session;
  @override
  Future<void> clear() async => _session = null;
}
