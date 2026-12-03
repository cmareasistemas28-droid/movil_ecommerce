abstract interface class GoogleIdentity {
  /// Returns an ID token, or null if the account chooser was dismissed.
  Future<String?> authenticate();
  Future<void> signOut();
}
