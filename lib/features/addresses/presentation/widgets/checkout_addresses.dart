import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/customer_status.dart';
import '../../../customer/domain/customer_models.dart';
import '../pages/address_form_page.dart';

class CheckoutAddresses extends StatefulWidget {
  const CheckoutAddresses({super.key});
  @override
  State<CheckoutAddresses> createState() => _CheckoutAddressesState();
}

class _CheckoutAddressesState extends State<CheckoutAddresses> {
  Object? _remoteIdentity;
  int? _sessionVersion;
  bool _refreshing = false,
      _loaded = false,
      _selecting = false,
      _adding = false;
  CustomerApiFailure? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final remote = ShopScope.of(context).customer;
    if (remote == null ||
        (identical(remote, _remoteIdentity) &&
            remote.sessionVersion == _sessionVersion)) {
      return;
    }
    _remoteIdentity = remote;
    _sessionVersion = remote.sessionVersion;
    _error = null;
    _loaded = false;
    _refreshing = _selecting = false;
    final version = remote.sessionVersion;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_isCurrent(remote, version) && remote.authenticated) _refresh();
    });
  }

  bool _isCurrent(Object? remote, int? version) {
    if (!mounted) return false;
    final current = ShopScope.of(context).customer;
    return identical(current, remote) && current?.sessionVersion == version;
  }

  Future<void> _refresh() async {
    final remote = ShopScope.of(context).customer;
    if (remote == null || !remote.authenticated || _refreshing) {
      return;
    }
    final version = remote.sessionVersion;
    setState(() {
      _refreshing = true;
      _error = null;
    });
    try {
      await remote.refreshAddresses();
    } on CustomerApiFailure catch (error) {
      if (_isCurrent(remote, version)) setState(() => _error = error);
    } catch (_) {
      if (_isCurrent(remote, version)) {
        setState(
          () => _error = const CustomerApiFailure(
            'No se pudieron cargar tus direcciones. Inténtalo de nuevo.',
          ),
        );
      }
    } finally {
      if (_isCurrent(remote, version)) {
        setState(() {
          _refreshing = false;
          _loaded = true;
        });
      }
    }
  }

  Future<void> _select(String id) async {
    final shop = ShopScope.of(context);
    final remote = shop.customer;
    if (_selecting ||
        (remote != null &&
            (!remote.authenticated ||
                remote.addressBusy ||
                remote.loadingAddresses ||
                _refreshing ||
                !_loaded ||
                !shop.addresses.any(
                  (address) =>
                      address.id == id &&
                      address.hasCoverage &&
                      address.shippingCents != null,
                )))) {
      return;
    }
    final version = remote?.sessionVersion;
    setState(() {
      _selecting = true;
      _error = null;
    });
    try {
      if (remote == null) {
        await accountAction(context, () => shop.selectAddress(id));
      } else {
        await remote.selectAddress(id);
      }
    } on CustomerApiFailure catch (error) {
      if (_isCurrent(remote, version)) setState(() => _error = error);
    } catch (_) {
      if (_isCurrent(remote, version)) {
        setState(
          () => _error = const CustomerApiFailure(
            'No se pudo seleccionar la dirección. Inténtalo de nuevo.',
          ),
        );
      }
    } finally {
      if (_isCurrent(remote, version)) setState(() => _selecting = false);
    }
  }

  Future<void> _add() async {
    final remote = ShopScope.of(context).customer;
    if (_adding ||
        (remote != null && (!remote.authenticated || remote.addressBusy))) {
      return;
    }
    final version = remote?.sessionVersion;
    setState(() => _adding = true);
    try {
      final id = await openShopPage<String>(context, const AddressFormPage());
      if (id != null && _isCurrent(remote, version)) await _select(id);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shop = ShopScope.of(context);
    final remote = shop.customer;
    final authenticated = remote == null || remote.authenticated;
    final loading =
        remote != null && (!_loaded || _refreshing || remote.loadingAddresses);
    final busy = _selecting || _adding || (remote?.addressBusy ?? false);
    final error = _error ?? remote?.addressesError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Dirección de entrega',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        if (remote != null)
          CustomerStatus(
            controller: remote,
            loading: loading,
            error: error,
            onRetry: _refresh,
          ),
        if (authenticated) ...[
          if (!loading && error == null && shop.addresses.isEmpty)
            AccountCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Agrega una dirección para realizar tu compra.'),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: busy ? null : _add,
                    icon: const Icon(Icons.add_location_alt_outlined),
                    label: const Text('Agregar dirección'),
                  ),
                ],
              ),
            )
          else ...[
            if (shop.addresses.isNotEmpty) ...[
              const Text('Selecciona dónde quieres recibir tu pedido.'),
              const SizedBox(height: 12),
              RadioGroup<String>(
                groupValue: shop.selectedAddress?.id,
                onChanged: (id) {
                  if (id != null && !loading && !busy) _select(id);
                },
                child: Column(
                  children: [
                    for (final address in shop.addresses)
                      AccountCard(
                        child: RadioListTile<String>(
                          key: ValueKey('checkout-address-${address.id}'),
                          value: address.id,
                          enabled:
                              !loading &&
                              !busy &&
                              (remote == null ||
                                  (address.hasCoverage &&
                                      address.shippingCents != null)),
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            address.street,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(address.region),
                              if (remote != null) ...[
                                if (address.isPrimary)
                                  const Text(
                                    'Principal',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                if (address.contactName.isNotEmpty ||
                                    address.contactPhone.isNotEmpty)
                                  Text(
                                    [address.contactName, address.contactPhone]
                                        .where((text) => text.isNotEmpty)
                                        .join(' · '),
                                  ),
                                if (address.reference?.isNotEmpty == true)
                                  Text('Referencia: ${address.reference}'),
                                if (!address.hasCoverage)
                                  const Text('Sin cobertura de entrega')
                                else if (address.shippingCents == null)
                                  const Text('Tarifa de envío no disponible')
                                else
                                  Text(
                                    'Envío: S/ ${(address.shippingCents! / 100).toStringAsFixed(2)}',
                                  ),
                                if (address.hasCoverage &&
                                    address.deliveryTime?.isNotEmpty == true)
                                  Text('Plazo: ${address.deliveryTime}'),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: busy ? null : _add,
                icon: const Icon(Icons.add),
                label: const Text('Agregar dirección'),
              ),
            ),
          ],
        ],
      ],
    );
  }
}
