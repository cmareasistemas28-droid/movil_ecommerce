import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/customer_status.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../../customer/domain/customer_models.dart';
import '../../domain/entities/customer_address.dart';

class AddressFormPage extends StatefulWidget {
  const AddressFormPage({super.key, this.address});
  final CustomerAddress? address;
  @override
  State<AddressFormPage> createState() => _AddressFormPageState();
}

class _AddressFormPageState extends State<AddressFormPage> {
  GlobalKey<FormState> _form = GlobalKey<FormState>();
  late final _fields = [
    widget.address?.department,
    widget.address?.province,
    widget.address?.district,
    widget.address?.street,
  ].map((text) => TextEditingController(text: text ?? '')).toList();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _reference = TextEditingController();
  late CustomerAddress? _editing = widget.address;
  Object? _remoteIdentity;
  int? _sessionVersion;
  String? _ubigeo;
  bool _saving = false, _loadingAreas = false;
  CustomerApiFailure? _submitError, _areasError;
  Map<String, String> _errors = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final remote = ShopScope.of(context).customer;
    if (remote == null ||
        (identical(remote, _remoteIdentity) &&
            remote.sessionVersion == _sessionVersion)) {
      return;
    }
    if (_remoteIdentity != null) _editing = null;
    _remoteIdentity = remote;
    _sessionVersion = remote.sessionVersion;
    _form = GlobalKey<FormState>();
    _submitError = _areasError = null;
    _errors = {};
    _loadingAreas = false;
    _fields[0].text = 'Junín';
    _fields[1].text = 'Huancayo';
    _fields[3].text = _editing?.street ?? '';
    _ubigeo = _editing?.ubigeo;
    _name.text = _editing?.contactName.isNotEmpty == true
        ? _editing!.contactName
        : remote.user?.fullName ?? '';
    _phone.text = _editing?.contactPhone.isNotEmpty == true
        ? _editing!.contactPhone
        : remote.user?.phone ?? '';
    _reference.text = _editing?.reference ?? '';
    final version = remote.sessionVersion;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_isCurrent(remote, version) && remote.authenticated) _loadAreas();
    });
  }

  bool _isCurrent(Object? remote, int? version) {
    if (!mounted) return false;
    final current = ShopScope.of(context).customer;
    return identical(current, remote) && current?.sessionVersion == version;
  }

  Future<void> _loadAreas() async {
    final remote = ShopScope.of(context).customer;
    if (remote == null || !remote.authenticated || _loadingAreas) return;
    final version = remote.sessionVersion;
    setState(() {
      _loadingAreas = true;
      _areasError = null;
    });
    try {
      await remote.loadDeliveryAreas();
    } on CustomerApiFailure catch (error) {
      if (_isCurrent(remote, version)) setState(() => _areasError = error);
    } catch (_) {
      if (_isCurrent(remote, version)) {
        setState(
          () => _areasError = const CustomerApiFailure(
            'No se pudieron cargar los distritos. Inténtalo de nuevo.',
          ),
        );
      }
    } finally {
      if (_isCurrent(remote, version)) setState(() => _loadingAreas = false);
    }
  }

  @override
  void dispose() {
    for (final field in [..._fields, _name, _phone, _reference]) {
      field.dispose();
    }
    super.dispose();
  }

  void _clearError(String field) {
    if (_errors.containsKey(field) || _submitError != null) {
      setState(() {
        _errors.remove(field);
        _submitError = null;
      });
    }
  }

  Future<void> _save() async {
    final shop = ShopScope.of(context);
    final remote = shop.customer;
    if (_saving ||
        (remote != null &&
            (!remote.authenticated ||
                remote.addressBusy ||
                _loadingAreas ||
                remote.loadingDeliveryAreas ||
                remote.deliveryAreasError != null ||
                _areasError != null)) ||
        !(_form.currentState?.validate() ?? false)) {
      return;
    }
    final version = remote?.sessionVersion;
    setState(() {
      _saving = true;
      _submitError = null;
    });
    try {
      if (remote == null) {
        await accountAction(context, () async {
          final address = await shop.saveAddress(
            id: widget.address?.id,
            department: _fields[0].text,
            province: _fields[1].text,
            district: _fields[2].text,
            street: _fields[3].text,
          );
          if (mounted) Navigator.pop(context, address.id);
        });
      } else {
        final area = remote.deliveryAreas.firstWhere(
          (area) => area.ubigeo == _ubigeo,
        );
        final address = await remote.saveAddress(
          AddressInput(
            street: _fields[3].text.trim(),
            ubigeo: area.ubigeo,
            reference: _reference.text.trim(),
            contactName: _name.text.trim(),
            contactPhone: _phone.text.trim(),
          ),
          id: _editing?.id,
        );
        if (mounted && _isCurrent(remote, version) && remote.authenticated) {
          Navigator.pop(context, address.id);
        }
      }
    } on CustomerApiFailure catch (error) {
      if (_isCurrent(remote, version)) {
        setState(() {
          _submitError = error;
          _errors = Map.of(error.fields);
        });
      }
    } catch (_) {
      if (_isCurrent(remote, version)) {
        setState(
          () => _submitError = const CustomerApiFailure(
            'No se pudo guardar la dirección. Inténtalo de nuevo.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _input({
    required String field,
    required String label,
    required TextEditingController controller,
    required int maxLength,
    required bool enabled,
    bool optional = false,
    bool phone = false,
    int maxLines = 1,
    Key? key,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      key: key ?? ValueKey('address-$field'),
      controller: controller,
      enabled: enabled,
      maxLength: maxLength,
      maxLines: maxLines,
      keyboardType: phone ? TextInputType.phone : TextInputType.text,
      inputFormatters: phone ? [FilteringTextInputFormatter.digitsOnly] : null,
      textCapitalization: phone
          ? TextCapitalization.none
          : TextCapitalization.sentences,
      textInputAction: TextInputAction.next,
      decoration: accountInput(context, label).copyWith(
        helperText: phone ? '9 dígitos, empieza con 9.' : null,
        errorMaxLines: 3,
      ),
      forceErrorText: _errors[field],
      onChanged: (_) => _clearError(field),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) return optional ? null : 'Completa este campo.';
        if (text.length > maxLength) return 'Máximo $maxLength caracteres.';
        if (phone && !RegExp(r'^9\d{8}$').hasMatch(text)) {
          return 'Ingresa un celular de 9 dígitos que empiece con 9.';
        }
        return null;
      },
    ),
  );

  List<Widget> _remoteFields(List<DeliveryArea> areas, bool enabled) {
    final selected = areas.where((area) => area.ubigeo == _ubigeo).firstOrNull;
    return [
      for (var index = 0; index < 2; index++) ...[
        TextFormField(
          key: ValueKey('address-field-$index'),
          controller: _fields[index],
          readOnly: true,
          decoration: accountInput(
            context,
            index == 0 ? 'Departamento' : 'Provincia',
          ).copyWith(suffixIcon: const Icon(Icons.lock_outline)),
        ),
        const SizedBox(height: 16),
      ],
      DropdownButtonFormField<String>(
        key: ValueKey('address-district-$_sessionVersion-${selected?.ubigeo}'),
        initialValue: selected?.ubigeo,
        isExpanded: true,
        itemHeight: null,
        decoration: accountInput(context, 'Distrito').copyWith(
          helperText: 'Solo distritos con cobertura en Huancayo.',
          helperMaxLines: 3,
          errorMaxLines: 3,
        ),
        forceErrorText: _errors['ubigeo'],
        items: [
          for (final area in areas)
            DropdownMenuItem(value: area.ubigeo, child: Text(area.district)),
        ],
        onChanged: enabled && areas.isNotEmpty
            ? (value) {
                _clearError('ubigeo');
                setState(() => _ubigeo = value);
              }
            : null,
        validator: (value) => areas.any((area) => area.ubigeo == value)
            ? null
            : 'Selecciona un distrito con cobertura.',
      ),
      const SizedBox(height: 16),
      if (enabled && _ubigeo != null && selected == null)
        const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: Text(
            'El distrito guardado no tiene cobertura. Selecciona otro distrito.',
          ),
        ),
      if (selected != null)
        AccountCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Envío: S/ ${(selected.costCents / 100).toStringAsFixed(2)}',
              ),
              if (selected.deliveryTime.isNotEmpty)
                Text('Plazo: ${selected.deliveryTime}'),
            ],
          ),
        ),
      _input(
        key: const ValueKey('address-field-3'),
        field: 'direccion',
        label: 'Dirección',
        controller: _fields[3],
        maxLength: 255,
        maxLines: 3,
        enabled: enabled,
      ),
      _input(
        field: 'referencia',
        label: 'Referencia (opcional)',
        controller: _reference,
        maxLength: 255,
        maxLines: 2,
        optional: true,
        enabled: enabled,
      ),
      _input(
        field: 'nombre_contacto',
        label: 'Nombre de contacto',
        controller: _name,
        maxLength: 150,
        enabled: enabled,
      ),
      _input(
        field: 'telefono_contacto',
        label: 'Celular de contacto',
        controller: _phone,
        maxLength: 9,
        phone: true,
        enabled: enabled,
      ),
    ];
  }

  Widget _formScroll({required bool remote, required List<Widget> children}) {
    if (!remote) {
      return ListView(padding: const EdgeInsets.all(20), children: children);
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final remote = ShopScope.of(context).customer;
    final authenticated = remote == null || remote.authenticated;
    final loading = _loadingAreas || (remote?.loadingDeliveryAreas ?? false);
    final areasError = _areasError ?? remote?.deliveryAreasError;
    final busy = _saving || (remote?.addressBusy ?? false);
    if (!authenticated) {
      return Scaffold(
        appBar: AppBar(title: const Text('Dirección de entrega')),
        body: SafeArea(
          child: ShopWidth(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                CustomerStatus(controller: remote, loading: false, error: null),
              ],
            ),
          ),
        ),
      );
    }
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _editing == null ? 'Nueva dirección' : 'Editar dirección',
          ),
        ),
        body: SafeArea(
          child: ShopWidth(
            child: Form(
              key: _form,
              child: _formScroll(
                remote: remote != null,
                children: [
                  if (remote != null)
                    CustomerStatus(
                      controller: remote,
                      loading: loading,
                      error: _submitError ?? areasError,
                      onRetry: areasError == null ? null : _loadAreas,
                    ),
                  if (authenticated) ...[
                    Text(
                      'Dirección de entrega',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text('Completa los datos para recibir tus pedidos.'),
                    const SizedBox(height: 24),
                    if (remote != null) ...[
                      if (!loading &&
                          areasError == null &&
                          remote.deliveryAreas.isEmpty)
                        AccountCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'No hay distritos de entrega disponibles.',
                              ),
                              TextButton(
                                onPressed: _loadAreas,
                                child: const Text('Reintentar'),
                              ),
                            ],
                          ),
                        ),
                      ..._remoteFields(
                        remote.deliveryAreas,
                        !busy && !loading && areasError == null,
                      ),
                    ] else
                      for (var index = 0; index < 4; index++) ...[
                        TextFormField(
                          key: ValueKey('address-field-$index'),
                          controller: _fields[index],
                          enabled: !_saving,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: index == 3
                              ? TextInputAction.done
                              : TextInputAction.next,
                          maxLength: 200,
                          maxLines: index == 3 ? 3 : 1,
                          decoration: accountInput(
                            context,
                            const [
                              'Departamento',
                              'Provincia',
                              'Distrito',
                              'Dirección',
                            ][index],
                          ).copyWith(counterText: ''),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Completa este campo.'
                              : null,
                        ),
                        const SizedBox(height: 16),
                      ],
                    FilledButton(
                      key: const Key('save-address'),
                      onPressed:
                          busy ||
                              loading ||
                              areasError != null ||
                              (remote != null && remote.deliveryAreas.isEmpty)
                          ? null
                          : _save,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 52),
                        shape: const StadiumBorder(),
                      ),
                      child: Text(busy ? 'Guardando…' : 'Guardar dirección'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
