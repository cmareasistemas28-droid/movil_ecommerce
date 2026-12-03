import '../entities/auth_session.dart';
import '../entities/registration_request.dart';
import '../entities/google_auth_result.dart';

abstract interface class AuthRepository {
  Future<AuthSession> register(RegistrationRequest request);
  Future<AuthSession> login(String email, String password);
  Future<GoogleAuthResult> google(String idToken);
  Future<AuthSession> completeGoogleRegistration(
    GoogleRegistration registration,
    RegistrationRequest request,
  );
  Future<AuthUser> profile(String token);
  Future<void> logout(String token);
  Future<String> recoverPassword(String email);
}
