import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/router/instant_page_route.dart';
import '../../../../app/store/shop_scope.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../shared/widgets/shop_bottom_navigation.dart';
import '../../../cart/presentation/pages/cart_page.dart';
import '../../../products/presentation/pages/products_page.dart';
import '../../../products/presentation/pages/catalog_page.dart';
import '../../../orders/presentation/pages/orders_page.dart';
import '../../../profile/presentation/pages/profile_page.dart';
import '../../../profile/presentation/widgets/customer_drawer.dart';
import '../../../addresses/presentation/pages/addresses_page.dart';
import '../../../notifications/presentation/pages/notifications_page.dart';
import '../../../reviews/presentation/pages/my_reviews_page.dart';
import '../../../returns/presentation/pages/returns_page.dart';
import 'home_content.dart';
import '../../../auth/presentation/pages/registration_page.dart';
import '../../../auth/presentation/pages/login_page.dart';
import '../../../auth/domain/entities/google_auth_result.dart';
import '../../../auth/domain/entities/registration_failure.dart';
import '../../../auth/presentation/providers/auth_scope.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _showProfile = false;
  bool _dark = false;
  bool _drawerOpen = false;
  int _selectedIndex = 0;

  void _selectDestination(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (index == 4) {
      setState(() => _drawerOpen = true);
      return;
    }
    setState(() {
      _drawerOpen = false;
      _showProfile = false;
      _selectedIndex = index;
    });
  }

  void _openProfile() {
    setState(() {
      _drawerOpen = false;
      _showProfile = true;
    });
  }

  void _closeMenu() => setState(() => _drawerOpen = false);

  void _signedIn() {
    final notice = AuthScope.of(context).notice;
    if (notice != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(notice)));
    }
    setState(() {
      _showProfile = false;
      _drawerOpen = true;
    });
  }

  Future<void> _signOut() async {
    final auth = AuthScope.of(context);
    if (auth.isSignedIn || auth.hasPendingSession) {
      if (auth.busy) return;
      final signedOut = await auth.signOut();
      if (!mounted) return;
      if (!signedOut) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(auth.notice ?? 'No se pudo cerrar la sesión.'),
          ),
        );
        return;
      }
      if (auth.notice != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(auth.notice!)));
      }
    }
    setState(() {
      _drawerOpen = false;
      _showProfile = true;
    });
  }

  Future<void> _openRegistration({
    GoogleRegistration? googleRegistration,
  }) async {
    final created = await Navigator.of(context).push<bool>(
      InstantPageRoute(
        builder: (_) => Theme(
          data: AppTheme.reference(dark: _dark),
          child: RegistrationPage(googleRegistration: googleRegistration),
        ),
      ),
    );
    if (!mounted || created != true) return;
    setState(() {
      _showProfile = false;
      _drawerOpen = true;
    });
  }

  Future<void> _openLogin() async {
    final result = await Navigator.push<bool>(
      context,
      InstantPageRoute(
        builder: (_) => Theme(
          data: AppTheme.reference(dark: _dark),
          child: const LoginPage(),
        ),
      ),
    );
    if (mounted && result == true) _signedIn();
  }

  Future<void> _signInWithGoogle() async {
    final auth = AuthScope.of(context);
    if (auth.busy) return;
    try {
      final registration = await auth.signInWithGoogle();
      if (!mounted) return;
      if (registration != null) {
        await _openRegistration(googleRegistration: registration);
      } else if (auth.isSignedIn) {
        _signedIn();
      }
    } on RegistrationFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.fields.values.firstOrNull ?? error.message),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo iniciar sesión con Google. Inténtalo de nuevo.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _retryProfile() async {
    final auth = AuthScope.of(context);
    try {
      await auth.retryProfile();
      if (mounted && auth.isSignedIn) _signedIn();
    } on RegistrationFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  void _backToHome() => setState(() {
    _drawerOpen = false;
    _showProfile = false;
    _selectedIndex = 0;
  });

  void _openCatalog({bool favorites = false}) {
    _closeMenu();
    Navigator.of(context).push(
      InstantPageRoute<void>(
        builder: (_) => Theme(
          data: AppTheme.reference(dark: _dark),
          child: CatalogPage(
            favorites: favorites,
            onExplore: _exploreProductsFromAccount,
          ),
        ),
      ),
    );
  }

  void _exploreProductsFromAccount() {
    Navigator.of(context).pop();
    _selectDestination(1);
  }

  void _openAccount(Widget page) {
    _closeMenu();
    Navigator.of(context).push<void>(
      InstantPageRoute<void>(
        builder: (_) => Theme(
          data: AppTheme.reference(dark: _dark),
          child: page,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: AppTheme.reference(dark: _dark),
    child: Builder(
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        final auth = AuthScope.of(context);
        final signedIn = auth.isSignedIn;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: _dark ? Brightness.light : Brightness.dark,
            systemNavigationBarColor: colors.surface,
            systemNavigationBarIconBrightness: _dark
                ? Brightness.light
                : Brightness.dark,
          ),
          child: PopScope(
            canPop:
                !auth.busy &&
                !_drawerOpen &&
                !_showProfile &&
                _selectedIndex == 0,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) {
                if (auth.busy) return;
                if (_drawerOpen) {
                  _closeMenu();
                } else {
                  _backToHome();
                }
              }
            },
            child: Scaffold(
              body: Stack(
                fit: StackFit.expand,
                children: [
                  ExcludeSemantics(
                    excluding: _drawerOpen,
                    child: IgnorePointer(
                      ignoring: _drawerOpen,
                      child: _showProfile
                          ? ProfilePage(
                              key: ValueKey(auth.user?.accountKey ?? 'guest'),
                              onBack: _backToHome,
                              isSignedIn: signedIn,
                              user: auth.user,
                              onRegister: auth.canRegister
                                  ? _openRegistration
                                  : null,
                              onLogin: auth.canRegister ? _openLogin : null,
                              onGoogleSignIn: auth.canUseGoogle
                                  ? _signInWithGoogle
                                  : null,
                              onSignOut: _signOut,
                            )
                          : _selectedIndex == 1
                          ? const ProductsPage()
                          : _selectedIndex == 2
                          ? CartPage(
                              onExplore: () => _selectDestination(1),
                              onOrderPlaced: () => _selectDestination(3),
                            )
                          : _selectedIndex == 3
                          ? const OrdersPage()
                          : HomeContent(
                              key: const Key('home-content'),
                              onCart: () => _selectDestination(2),
                            ),
                    ),
                  ),
                  if (_drawerOpen)
                    Positioned.fill(
                      child: CustomerDrawer(
                        isSignedIn: signedIn,
                        user: auth.user,
                        onRegister: auth.canRegister ? _openRegistration : null,
                        onProfile: _openProfile,
                        onClose: _closeMenu,
                        onSignIn: auth.canUseGoogle ? _signInWithGoogle : null,
                        onLogin: auth.canRegister ? _openLogin : null,
                        onRetryProfile: auth.hasPendingSession
                            ? _retryProfile
                            : null,
                        notice: auth.notice,
                        onSignOut: _signOut,
                        onFavorites: () => _openCatalog(favorites: true),
                        onAddresses: () => _openAccount(const AddressesPage()),
                        onNotifications: () =>
                            _openAccount(const NotificationsPage()),
                        onOrders: () => _selectDestination(3),
                        onReturns: () => _openAccount(const ReturnsPage()),
                        onReviews: () => _openAccount(
                          MyReviewsPage(onExplore: _exploreProductsFromAccount),
                        ),
                        isDark: _dark,
                        onToggleTheme: () => setState(() => _dark = !_dark),
                      ),
                    ),
                  if (auth.busy && (_drawerOpen || _showProfile))
                    Positioned.fill(
                      child: ColoredBox(
                        color: colors.surface.withValues(alpha: .95),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(),
                              const SizedBox(height: 20),
                              Semantics(
                                liveRegion: true,
                                child: const Text('Verificando tu sesión…'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              bottomNavigationBar: ShopBottomNavigation(
                selectedIndex: _showProfile || _drawerOpen ? 4 : _selectedIndex,
                onSelected: _selectDestination,
                cartCount: ShopScope.of(context).cartCount,
              ),
            ),
          ),
        );
      },
    ),
  );
}
