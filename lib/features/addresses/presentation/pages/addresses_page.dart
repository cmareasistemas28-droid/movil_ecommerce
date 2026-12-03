import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/customer_status.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../../customer/domain/customer_models.dart';
import '../../domain/entities/customer_address.dart';
import 'address_form_page.dart';

class AddressesPage extends StatefulWidget {
  const AddressesPage({super.key});
  @override
  State<AddressesPage> createState() => _AddressesPageState();
}

class _AddressesPageState extends State<AddressesPage> {
  Object? _remoteIdentity;
  int? _sessionVersion;
  bool _refreshing = false, _loaded = false, _busy = false;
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
    _refreshing = _busy = false;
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
    if (remote == null || !remote.authenticated || _refreshing || _busy) {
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

  Future<void> _perform(Future<void> Function() action) async {
    final remote = ShopScope.of(context).customer;
    if (_busy ||
        (remote != null && (!remote.authenticated || remote.addressBusy))) {
      return;
    }
    final version = remote?.sessionVersion;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (remote == null) {
        await accountAction(context, action);
      } else {
        await action();
      }
    } on CustomerApiFailure catch (error) {
      if (_isCurrent(remote, version)) setState(() => _error = error);
    } catch (_) {
      if (_isCurrent(remote, version)) {
        setState(
          () => _error = const CustomerApiFailure(
            'No se pudieron guardar los cambios. Inténtalo de nuevo.',
          ),
        );
      }
    } finally {
      if (_isCurrent(remote, version)) setState(() => _busy = false);
    }
  }

  Future<void> _delete(CustomerAddress address) => _perform(() async {
    final shop = ShopScope.of(context);
    final remote = shop.customer;
    final version = remote?.sessionVersion;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar dirección'),
        content: Text(
          '¿Eliminar ${address.street}? Los pedidos realizados conservarán su dirección de entrega.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true &&
        _isCurrent(remote, version) &&
        (remote == null || remote.authenticated)) {
      if (remote == null) {
        await shop.deleteAddress(address.id);
      } else {
        await remote.deleteAddress(address.id);
      }
    }
  });

  @override
  Widget build(BuildContext context) {
    final shop = ShopScope.of(context);
    final remote = shop.customer;
    final authenticated = remote == null || remote.authenticated;
    final loading =
        remote != null && (!_loaded || _refreshing || remote.loadingAddresses);
    final error = _error ?? remote?.addressesError;
    final busy = _busy || (remote?.addressBusy ?? false);
    return AccountPage(
      title: 'Mis direcciones',
      actions: [
        if (remote != null && remote.authenticated)
          IconButton(
            tooltip: 'Actualizar direcciones',
            onPressed: loading || busy ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
      ],
      children: [
        if (remote != null)
          CustomerStatus(
            controller: remote,
            loading: loading,
            error: error,
            onRetry: _refresh,
          ),
        if (authenticated) ...[
          FilledButton.icon(
            onPressed: busy
                ? null
                : () => openShopPage<String>(context, const AddressFormPage()),
            icon: const Icon(Icons.add_location_alt_outlined),
            label: const Text('Agregar dirección'),
          ),
          const SizedBox(height: 24),
          if (remote?.addressBusy == true) ...[
            const LinearProgressIndicator(
              semanticsLabel: 'Actualizando dirección',
            ),
            const SizedBox(height: 16),
          ],
          if (!loading && error == null && shop.addresses.isEmpty)
            const EmptyState(
              icon: Icons.location_on_outlined,
              title: 'Guarda tu primera dirección',
              message: 'Agrega el departamento, provincia, distrito y dirección de entrega.',
            ),
          for (final address in shop.addresses)
            AccountCard(
              key: ValueKey('saved-address-${address.id}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (remote != null && address.isPrimary) ...[
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Chip(
                        avatar: Icon(Icons.star_outline, size: 20),
                        label: Text('Principal'),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    address.street,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    address.region,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (remote != null) ...[
                    if (address.contactName.isNotEmpty ||
                        address.contactPhone.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          [
                            address.contactName,
                            address.contactPhone,
                          ].where((text) => text.isNotEmpty).join(' · '),
                        ),
                      ),
                    if (address.reference?.isNotEmpty == true)
                      Text('Referencia: ${address.reference}'),
                    const SizedBox(height: 8),
                    if (!address.hasCoverage)
                      Text(
                        'Sin cobertura de entrega',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      )
                    else ...[
                      if (address.shippingCents != null)
                        Text(
                          'Envío: S/ ${(address.shippingCents! / 100).toStringAsFixed(2)}',
                        ),
                      if (address.deliveryTime?.isNotEmpty == true)
                        Text('Plazo: ${address.deliveryTime}'),
                    ],
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      if (remote != null && !address.isPrimary)
                        TextButton.icon(
                          onPressed: busy || loading
                              ? null
                              : () => _perform(
                                  () => remote.makePrimaryAddress(address.id),
                                ),
                          icon: const Icon(Icons.star_outline, size: 20),
                          label: const Text('Hacer principal'),
                        ),
                      TextButton.icon(
                        onPressed: busy || loading
                            ? null
                            : () => openShopPage<String>(
                                context,
                                AddressFormPage(address: address),
                              ),
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        label: const Text('Editar'),
                      ),
                      IconButton(
                        tooltip: 'Eliminar dirección ${address.street}',
                        onPressed: busy || loading
                            ? null
                            : () => _delete(address),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
