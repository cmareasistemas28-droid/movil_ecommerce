import 'package:google_sign_in/google_sign_in.dart' hide GoogleIdentity;

import '../../domain/entities/registration_failure.dart';
import '../../domain/repositories/google_identity.dart';

class NativeGoogleIdentity implements GoogleIdentity {
  static const serverClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '127553249422-7u24jr0rf2j8epecrmq9342plb2d6k2k.apps.googleusercontent.com',
  );
  static Future<void>? _initialization;
  Future<void> _initialize() async {
    try {
      await (_initialization ??= GoogleSignIn.instance.initialize(
        serverClientId: serverClientId,
      ));
    } catch (_) {
      // A failed initialization must not poison every subsequent attempt.
      _initialization = null;
      rethrow;
    }
  }

  @override
  Future<String?> authenticate() async {
    try {
      await _initialize();
      final google = GoogleSignIn.instance;
      if (!google.supportsAuthenticate()) {
        throw const RegistrationFailure(
          'El acceso con Google no está disponible en este dispositivo.',
        );
      }
      // Start a fresh account chooser, including after an unfinished signup.
      await google.signOut();
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      if (token == null || token.isEmpty) {
        throw const RegistrationFailure(
          'Google no devolvió una identificación válida. Inténtalo de nuevo.',
        );
      }
      return token;
    } on GoogleSignInException catch (error) {
      // On Android, Credential Manager can also report OAuth configuration
      // failures as "canceled" after an account was selected. It cannot be
      // distinguished from dismissing the chooser, so never swallow it.
      throw RegistrationFailure(switch (error.code) {
        GoogleSignInExceptionCode.canceled => 'No se completó el acceso con Google. Si elegiste tu cuenta y volvió a esta pantalla, la configuración de Google de la app debe revisarse. Puedes reintentarlo o iniciar sesión con correo.',
        GoogleSignInExceptionCode.clientConfigurationError => 'Google no reconoce esta aplicación. Es necesario revisar el identificador de Google y la firma de Android para habilitar el acceso.',
        GoogleSignInExceptionCode.providerConfigurationError => 'Google no está disponible en este dispositivo. Comprueba que los servicios de Google Play estén actualizados y vuelve a intentarlo.',
        GoogleSignInExceptionCode.interrupted =>
          'Se interrumpió el acceso con Google. Vuelve a intentarlo.',
        _ => 'No se pudo iniciar sesión con Google. Revisa tu conexión y vuelve a intentarlo.',
      });
    }
  }

  @override
  Future<void> signOut() async {
    await _initialize();
    await GoogleSignIn.instance.signOut();
  }
}
