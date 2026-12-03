class RegistrationFailure implements Exception {
  const RegistrationFailure(
    this.message, {
    this.fields = const {},
    this.statusCode,
  });
  final String message;
  final Map<String, String> fields;
  final int? statusCode;
  @override
  String toString() => message;
}
