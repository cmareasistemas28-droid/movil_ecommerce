import 'package:flutter/foundation.dart';

import '../../domain/entities/auth_session.dart';
import '../../domain/entities/google_auth_result.dart';
import '../../domain/entities/registration_request.dart';
import '../../domain/entities/registration_failure.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/google_identity.dart';
import '../../domain/repositories/session_storage.dart';

class AuthController extends ChangeNotifier {
  AuthController({this.repository, required this.storage, this.googleIdentity});
  final AuthRepository? repository;
  final SessionStorage storage;
  final GoogleIdentity? googleIdentity;
  AuthSession? _session, _pending;
  AuthSession? get session => _session;
  AuthUser? get user => _session?.user;
  bool get isSignedIn => _session != null;
  bool get hasPendingSession => _pending != null && !isSignedIn;
  bool get canRegister => repository != null;
  bool get canUseGoogle => repository != null && googleIdentity != null;
  bool _busy = false, _restoring = true, _disposed = false;
  bool get busy => _busy || _restoring;
  String? notice;
  Future<void>? _restore;
  Future<void> _storagePending = Future.value();
  Future<T> _withStorage<T>(Future<T> Function() action) {
    final operation = _storagePending.then((_) => action());
    _storagePending = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  Future<void> restore() => _restore ??= _restoreSession();

  Future<void> _restoreSession() async {
    try {
      _pending = await _withStorage(storage.read);
      if (_disposed) return;
      if (_pending != null && repository != null) await _loadProfile(_pending!);
    } on RegistrationFailure catch (error) {
      notice = error.message;
    } catch (_) {
      notice = 'No se pudo recuperar la sesión guardada.';
    } finally {
      _restoring = false;
      _notify();
    }
  }

  Future<void> _save(AuthSession session) async {
    if (_disposed) return;
    try {
      await _withStorage(() async {
        if (!_disposed) await storage.write(session);
      });
    } catch (_) {
      notice = 'No se pudo guardar la sesión para el próximo inicio de la app.';
    }
  }

  Future<void> _loadProfile(AuthSession candidate) async {
    try {
      final profile = await repository!.profile(candidate.token);
      if (_disposed) return;
      if (profile.accountKey != candidate.user.accountKey) {
        throw const RegistrationFailure(
          'No se pudo verificar la identidad de tu cuenta.',
        );
      }
      _session = AuthSession(
        token: candidate.token,
        user: profile,
        usedGoogle: candidate.usedGoogle,
      );
      _pending = null;
      await _save(_session!);
    } on RegistrationFailure catch (error) {
      if (error.statusCode == 401) {
        _session = null;
        _pending = null;
        try {
          await _withStorage(storage.clear);
        } catch (_) {
          /* The invalid token is never exposed to the UI. */
        }
        if (candidate.usedGoogle) {
          try {
            await googleIdentity?.signOut();
          } catch (_) {}
        }
      }
      rethrow;
    }
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    if (_busy) {
      throw const RegistrationFailure('Ya hay una solicitud en curso.');
    }
    if (repository == null) {
      throw const RegistrationFailure(
        'El acceso a tu cuenta no está disponible.',
      );
    }
    _busy = true;
    notice = null;
    _notify();
    try {
      await restore();
      return await action();
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<void> _accept(AuthSession candidate, {bool google = false}) async {
    _pending = AuthSession(
      token: candidate.token,
      user: candidate.user,
      usedGoogle: google,
    );
    // Keep a successful account creation even if loading its profile fails:
    // retrying loads the profile instead of creating the account twice.
    await _save(_pending!);
    await _loadProfile(_pending!);
  }

  Future<void> register(RegistrationRequest request) => _run(() async {
    if (isSignedIn) return;
    if (_pending != null) {
      if (_pending!.user.email.toLowerCase() !=
          request.email.trim().toLowerCase()) {
        _requireFreshAccess();
      }
      await _loadProfile(_pending!);
      return;
    }
    await _accept(await repository!.register(request));
  });

  Future<void> login(String email, String password) => _run(() async {
    _requireFreshAccess();
    await _accept(await repository!.login(email, password));
  });

  void _requireFreshAccess() {
    if (_pending != null) {
      throw const RegistrationFailure(
        'Hay una sesión pendiente de verificar. Carga tu perfil o cierra esa sesión antes de usar otra cuenta.',
      );
    }
  }

  Future<GoogleRegistration?> signInWithGoogle() => _run(() async {
    _requireFreshAccess();
    final identity = googleIdentity;
    if (identity == null) {
      throw const RegistrationFailure(
        'Google no está disponible en este dispositivo.',
      );
    }
    final idToken = await identity.authenticate();
    if (idToken == null) return null;
    final result = await repository!.google(idToken);
    if (result.session != null) await _accept(result.session!, google: true);
    return result.registration;
  });

  Future<void> completeGoogleRegistration(
    GoogleRegistration registration,
    RegistrationRequest request,
  ) => _run(() async {
    if (_pending != null) {
      if (!_pending!.usedGoogle ||
          _pending!.user.email.toLowerCase() !=
              registration.email.trim().toLowerCase()) {
        _requireFreshAccess();
      }
      await _loadProfile(_pending!);
      return;
    }
    await _accept(
      await repository!.completeGoogleRegistration(registration, request),
      google: true,
    );
  });

  Future<void> retryProfile() => _run(() async {
    if (_pending != null) await _loadProfile(_pending!);
  });

  Future<String> recoverPassword(String email) =>
      _run(() => repository!.recoverPassword(email));

  Future<bool> signOut() async {
    if (busy) return false;
    try {
      return await _run(() async {
        final current = _session ?? _pending;
        if (current != null) {
          try {
            await repository!.logout(current.token);
          } on RegistrationFailure catch (error) {
            if (error.statusCode != 401) rethrow;
          }
        }
        _session = null;
        _pending = null;
        try {
          await _withStorage(storage.clear);
        } catch (_) {
          notice = 'La sesión se cerró. No se pudo borrar la copia local; se verificará al volver a abrir la app.';
        }
        if (current?.usedGoogle == true) {
          try {
            await googleIdentity?.signOut();
          } catch (_) {
            notice = 'La sesión de la tienda se cerró. Google volverá a solicitar tu cuenta al continuar.';
          }
        }
        return true;
      });
    } on RegistrationFailure catch (error) {
      notice = error.message;
      return false;
    } catch (_) {
      notice = 'No se pudo cerrar la sesión. Inténtalo de nuevo.';
      return false;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> invalidateSession(String token) async {
    if (_disposed || (_session?.token != token && _pending?.token != token)) {
      return;
    }
    final google = (_session ?? _pending)?.usedGoogle == true;
    _session = null;
    _pending = null;
    notice = 'Tu sesión ya no es válida. Inicia sesión otra vez.';
    _notify();
    try {
      await _withStorage(storage.clear);
    } catch (_) {
      /* Never expose an invalid token as an active session. */
    }
    if (google) {
      try {
        await googleIdentity?.signOut();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
