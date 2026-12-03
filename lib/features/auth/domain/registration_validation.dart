abstract final class RegistrationValidation {
  static String? name(String? value, String label) =>
      value == null || value.trim().isEmpty
      ? 'Ingresa $label.'
      : value.trim().length > 100
      ? 'Máximo 100 caracteres.'
      : null;
  static String? email(String? value) {
    final text = value?.trim() ?? '';
    return text.length <= 255 &&
            RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)
        ? null
        : 'Ingresa un correo electrónico válido.';
  }

  static String? phone(String? value) =>
      RegExp(r'^9\d{8}$').hasMatch(value?.trim() ?? '')
      ? null
      : 'Ingresa un celular de 9 dígitos que empiece con 9.';
  static String? document(String type, String? value) {
    final text = value?.trim() ?? '';
    return switch (type) {
      'DNI' =>
        RegExp(r'^\d{8}$').hasMatch(text)
            ? null
            : 'El DNI debe tener 8 dígitos.',
      'CE' =>
        RegExp(r'^[A-Za-z0-9]{9,12}$').hasMatch(text)
            ? null
            : 'El CE debe tener de 9 a 12 letras o números.',
      'RUC' =>
        RegExp(r'^(10|15|16|17|20)\d{9}$').hasMatch(text)
            ? null
            : 'El RUC debe tener 11 dígitos y empezar con 10, 15, 16, 17 o 20.',
      _ => 'Selecciona DNI, CE o RUC.',
    };
  }

  static String? password(String? value) {
    final text = value ?? '';
    if (text.length < 8 ||
        RegExp(r'\s').hasMatch(text) ||
        RegExp(r'[A-Z]').allMatches(text).length < 2 ||
        RegExp(r'[a-z]').allMatches(text).length < 2 ||
        RegExp(r'[0-9]').allMatches(text).length < 2 ||
        RegExp(r'[^A-Za-z0-9\s]').allMatches(text).length < 2) {
      return 'Usa al menos 8 caracteres, 2 mayúsculas, 2 minúsculas, 2 números y 2 símbolos, sin espacios.';
    }
    return null;
  }
}
