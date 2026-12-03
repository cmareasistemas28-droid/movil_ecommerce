import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/data/preferences_customer_account_repository.dart';
import 'features/categories/data/repositories/api_category_repository.dart';
import 'features/products/data/repositories/api_storefront_repository.dart';
import 'features/auth/data/repositories/api_auth_repository.dart';
import 'features/auth/data/repositories/secure_session_storage.dart';
import 'features/auth/data/repositories/native_google_identity.dart';
import 'features/customer/data/api_customer_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final catalog = ApiStorefrontRepository();
  runApp(
    CibermaxApp(
      accountRepository: PreferencesCustomerAccountRepository(preferences),
      remoteCategories: ApiCategoryRepository(),
      remoteProducts: catalog,
      catalogRepository: catalog,
      authRepository: ApiAuthRepository(),
      googleIdentity: NativeGoogleIdentity(),
      customerRepository: ApiCustomerRepository(),
      sessionStorage: const SecureSessionStorage(),
      accountRepositoryForUser: (user) => PreferencesCustomerAccountRepository(
        preferences,
        accountKey: user?.accountKey,
      ),
    ),
  );
}
