import 'package:flutter/material.dart';

import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/customer/domain/customer_models.dart';
import '../../features/customer/presentation/customer_controller.dart';
import 'account_layout.dart';
import 'shop_layout.dart';

class CustomerStatus extends StatelessWidget {
  const CustomerStatus({
    super.key,
    required this.controller,
    this.loading = false,
    this.error,
    this.onRetry,
  });
  final CustomerController controller;
  final bool loading;
  final CustomerApiFailure? error;
  final Future<void> Function()? onRetry;
  @override
  Widget build(BuildContext context) {
    if (!controller.authenticated) {
      return EmptyState(
        icon: Icons.person_outline_rounded,
        title: 'Inicia sesión para continuar',
        message: 'Accede a tu cuenta para consultar y guardar tus datos.',
        action: FilledButton(
          onPressed: () => openShopPage<bool>(context, const LoginPage()),
          child: const Text('Iniciar sesión'),
        ),
      );
    }
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Column(
          children: [
            LinearProgressIndicator(),
            SizedBox(height: 12),
            Text('Cargando tus datos…'),
          ],
        ),
      );
    }
    final failure = error;
    if (failure == null) return const SizedBox.shrink();
    return AccountCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(liveRegion: true, child: Text(failure.message)),
          const SizedBox(height: 8),
          if (failure.documentsPending)
            FilledButton(
              onPressed: () =>
                  openShopPage<void>(context, _LegalDocumentsPage(controller)),
              child: const Text('Revisar documentos'),
            )
          else if (onRetry != null)
            OutlinedButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
      ),
    );
  }
}

class _LegalDocumentsPage extends StatefulWidget {
  const _LegalDocumentsPage(this.controller);
  final CustomerController controller;
  @override
  State<_LegalDocumentsPage> createState() => _LegalDocumentsPageState();
}

class _LegalDocumentsPageState extends State<_LegalDocumentsPage> {
  List<LegalDocument>? _documents;
  CustomerApiFailure? _error;
  bool _loading = true, _saving = false, _accepted = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final docs = await widget.controller.legalDocuments();
      if (mounted) setState(() => _documents = docs);
    } on CustomerApiFailure catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving || !_accepted || _documents?.isNotEmpty != true) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.acceptLegalDocuments();
      if (mounted) Navigator.pop(context);
    } on CustomerApiFailure catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AccountPage(
      title: 'Documentos actualizados',
      children: [
        const Text(
          'Revisa los documentos vigentes de la tienda para continuar.',
        ),
        const SizedBox(height: 20),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) ...[
          Text(_error!.message),
          TextButton(
            onPressed: _loading || _saving ? null : _load,
            child: const Text('Reintentar'),
          ),
        ],
        for (final document in _documents ?? <LegalDocument>[])
          AccountCard(child: SelectableText(document.body)),
        if (!_loading && _documents?.isEmpty == true)
          const Text('No tienes documentos pendientes de aceptación.'),
        if (!_loading && _documents?.isEmpty == true)
          FilledButton(
            onPressed: () async {
              await widget.controller.refreshAll();
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Volver a mi cuenta'),
          ),
        if (_documents?.isNotEmpty == true) ...[
          CheckboxListTile(
            value: _accepted,
            onChanged: _saving
                ? null
                : (value) => setState(() => _accepted = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text('He leído y acepto los documentos mostrados.'),
          ),
          FilledButton(
            onPressed: _accepted && !_saving && widget.controller.authenticated
                ? _save
                : null,
            child: Text(_saving ? 'Guardando…' : 'Aceptar y continuar'),
          ),
        ],
      ],
    ),
  );
}
