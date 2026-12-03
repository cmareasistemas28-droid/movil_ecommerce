class RegistrationRequest {
  const RegistrationRequest({
    required this.firstNames,
    required this.lastNames,
    required this.documentType,
    required this.documentNumber,
    required this.email,
    required this.phone,
    required this.password,
    required this.confirmation,
    required this.acceptsTerms,
    this.acceptsMarketing = false,
  });
  final String firstNames,
      lastNames,
      documentType,
      documentNumber,
      email,
      phone;
  final String password, confirmation;
  final bool acceptsTerms, acceptsMarketing;

  Map<String, Object> toJson() => {
    'nombres': firstNames.trim(),
    'apellidos': lastNames.trim(),
    'tipo_documento': documentType,
    'numero_documento': documentNumber.trim(),
    'email': email.trim(),
    'telefono': phone.trim(),
    'password': password,
    'password_confirmation': confirmation,
    'acepta_terminos': acceptsTerms,
    'acepta_finalidades': acceptsMarketing,
    'device_name': 'Ciber-Max móvil',
  };
}
