import 'auth_session.dart';

class GoogleRegistration {
  const GoogleRegistration({
    required this.token,
    required this.email,
    required this.firstNames,
    required this.lastNames,
    this.photo,
  });
  final String token, email, firstNames, lastNames;
  final String? photo;

  factory GoogleRegistration.fromJson(Map<String, dynamic> data) {
    final account = data['cuenta'];
    if (data['requiere_registro'] != true ||
        data['registro_token'] is! String ||
        (data['registro_token'] as String).isEmpty ||
        account is! Map<String, dynamic> ||
        account['email'] is! String) {
      throw const FormatException('Registro de Google incompleto.');
    }
    return GoogleRegistration(
      token: data['registro_token'] as String,
      email: account['email'] as String,
      firstNames: account['nombres'] as String? ?? '',
      lastNames: account['apellidos'] as String? ?? '',
      photo: account['foto'] as String?,
    );
  }
}

class GoogleAuthResult {
  const GoogleAuthResult.signedIn(AuthSession value)
    : session = value,
      registration = null;
  const GoogleAuthResult.registrationRequired(GoogleRegistration value)
    : registration = value,
      session = null;
  final AuthSession? session;
  final GoogleRegistration? registration;
}
