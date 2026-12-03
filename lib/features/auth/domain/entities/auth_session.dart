import 'registration_request.dart';

class AuthUser {
  const AuthUser({
    this.id,
    required this.firstNames,
    required this.lastNames,
    required this.email,
    required this.phone,
    required this.documentType,
    required this.documentNumber,
    this.photo,
    this.birthDate,
  });
  final String? id;
  final String? photo;
  final DateTime? birthDate;
  final String firstNames,
      lastNames,
      email,
      phone,
      documentType,
      documentNumber;
  String get fullName => '$firstNames $lastNames'.trim();
  String get accountKey => id == null ? email.toLowerCase() : 'user-$id';
  String get displayPhone =>
      RegExp(r'^9\d{8}$').hasMatch(phone) ? '+51$phone' : phone;

  Map<String, Object?> toJson() => {
    'id': id,
    'nombres': firstNames,
    'apellidos': lastNames,
    'email': email,
    'telefono': phone,
    'tipo_documento': documentType,
    'numero_documento': documentNumber,
    'foto': photo,
    'fecha_nacimiento': birthDate?.toIso8601String().split('T').first,
  };

  factory AuthUser.fromJson(
    Map<String, dynamic> json, {
    RegistrationRequest? fallback,
  }) {
    String text(String key, String? alternative) =>
        json[key] is String ? (json[key] as String).trim() : alternative ?? '';
    final id = json['id_usuario'] ?? json['id'];
    final user = AuthUser(
      id: id?.toString(),
      firstNames: text('nombres', fallback?.firstNames),
      lastNames: text('apellidos', fallback?.lastNames),
      email: text('email', fallback?.email),
      phone: text('telefono', fallback?.phone),
      documentType: text('tipo_documento', fallback?.documentType),
      documentNumber: text('numero_documento', fallback?.documentNumber),
      photo: json['foto'] as String?,
      birthDate: DateTime.tryParse(text('fecha_nacimiento', null)),
    );
    if (user.firstNames.isEmpty || user.email.isEmpty) {
      throw const FormatException('Datos de sesión incompletos.');
    }
    return user;
  }
}

class AuthSession {
  const AuthSession({
    required this.token,
    required this.user,
    this.usedGoogle = false,
  });
  final String token;
  final AuthUser user;
  final bool usedGoogle;
  Map<String, String> get authorizationHeaders => {
    'Authorization': 'Bearer $token',
  };
  Map<String, Object?> toJson() => {
    'token': token,
    'usuario': user.toJson(),
    'used_google': usedGoogle,
  };

  factory AuthSession.fromJson(
    Map<String, dynamic> json, {
    RegistrationRequest? fallback,
  }) {
    final token = json['token'];
    if (token is! String ||
        token.trim().isEmpty ||
        (json['token_type'] != null && json['token_type'] != 'Bearer')) {
      throw const FormatException('No se recibió una sesión válida.');
    }
    final rawUser = json['usuario'];
    if (rawUser is! Map<String, dynamic>) {
      throw const FormatException('No se recibió el usuario de la sesión.');
    }
    return AuthSession(
      token: token,
      user: AuthUser.fromJson(rawUser, fallback: fallback),
      usedGoogle: json['used_google'] == true,
    );
  }
}
