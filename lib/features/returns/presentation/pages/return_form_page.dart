import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../../orders/domain/entities/customer_order.dart';
import '../../../cart/presentation/widgets/quantity_selector.dart';
import '../../data/device_evidence_picker.dart';
import '../../domain/entities/return_draft.dart';
import '../providers/return_draft_controller.dart';
import '../widgets/return_evidence_grid.dart';
import '../widgets/return_widgets.dart';
import 'return_review_page.dart';

class ReturnFormPage extends StatefulWidget {
  const ReturnFormPage({
    super.key,
    this.orderId,
    this.draft,
    this.picker = const DeviceEvidencePicker(),
  });
  final String? orderId;
  final ReturnDraft? draft;
  final ReturnEvidencePicker picker;
  @override
  State<ReturnFormPage> createState() => _ReturnFormPageState();
}

class _ReturnFormPageState extends State<ReturnFormPage> {
  final _form = GlobalKey<FormState>();
  final _scroll = ScrollController();
  late final _description = TextEditingController(
    text: widget.draft?.description,
  );
  late String? _orderId = widget.draft?.orderId ?? widget.orderId;
  late String? _productId = widget.draft?.product.productId;
  late String? _reason = widget.draft?.reason;
  late ReturnType _type = widget.draft?.type ?? ReturnType.exchange;
  late int _quantity = widget.draft?.quantity ?? 1;
  late final List<ReturnEvidence> _files = [...?widget.draft?.evidence];
  int? _session;
  bool _picking = false, _reviewing = false;
  ReturnDraftController? get _store => ShopScope.of(context).returnDrafts;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final version = _store?.sessionVersion;
    if (_session != null && _session != version) {
      _orderId = _productId = _reason = null;
      _quantity = 1;
      _description.clear();
      _files.clear();
      _type = ReturnType.exchange;
    }
    _session = version;
  }

  @override
  void dispose() {
    _description.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _pick(EvidenceSource source) async {
    if (_picking) return;
    final version = _session;
    setState(() => _picking = true);
    try {
      final file = await widget.picker.pick(source);
      if (mounted &&
          version == _store?.sessionVersion &&
          _store?.authenticated == true &&
          file != null) {
        setState(() {
          if (!_files.any((f) => f.path == file.path)) _files.add(file);
        });
      }
    } on PlatformException catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo abrir la cámara o la galería. Revisa los permisos e inténtalo de nuevo.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo adjuntar el archivo. Inténtalo de nuevo.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _review(CustomerOrder? order, OrderLine? line) async {
    if (_reviewing) return;
    if (!_form.currentState!.validate()) {
      _scroll.jumpTo(0);
      return;
    }
    if (order == null || line == null) return;
    if (_quantity < 1 ||
        _quantity > line.quantity ||
        _store?.authenticated != true) {
      return;
    }
    setState(() => _reviewing = true);
    final now = DateTime.now();
    final draft = ReturnDraft(
      id: widget.draft?.id ?? 'draft-${now.microsecondsSinceEpoch}',
      orderId: order.id,
      product: line,
      quantity: _quantity,
      type: _type,
      reason: _reason!,
      description: _description.text.trim(),
      createdAt: widget.draft?.createdAt ?? now,
      evidence: _files,
    );
    final saved = await openShopPage<bool>(
      context,
      ReturnReviewPage(draft: draft, sessionVersion: _session!),
    );
    if (!mounted) return;
    setState(() => _reviewing = false);
    if (saved == true) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final orders = ShopScope.of(context).orders;
    final order = orders.where((o) => o.id == _orderId).firstOrNull;
    final line = order?.lines
        .where((l) => l.productId == _productId)
        .firstOrNull;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva solicitud')),
      body: SafeArea(
        child: ShopWidth(
          child: Form(
            key: _form,
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (store?.authenticated != true)
                    const ReturnInfo(
                      title: 'Inicia sesión',
                      message: 'Accede a tu cuenta para preparar un cambio o devolución.',
                    )
                  else ...[
                    Text(
                      'Cuéntanos qué ocurrió',
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Selecciona tu compra y describe el problema.',
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text('1. Tu compra', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 12),
                    AccountCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<String>(
                            key: ValueKey('return-order-$_session'),
                            initialValue: order?.id,
                            isExpanded: true,
                            decoration: accountInput(context, 'Pedido'),
                            itemHeight: null,
                            selectedItemBuilder: (_) => [
                              for (final o in orders)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'Pedido ${o.id} · ${accountDate(context, o.createdAt)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            items: [
                              for (final o in orders)
                                DropdownMenuItem(
                                  value: o.id,
                                  child: Text(
                                    'Pedido ${o.id} · ${accountDate(context, o.createdAt)}',
                                  ),
                                ),
                            ],
                            onChanged: orders.isEmpty
                                ? null
                                : (id) => setState(() {
                                    _orderId = id;
                                    _productId = null;
                                    _quantity = 1;
                                  }),
                            validator: (_) =>
                                order == null ? 'Selecciona el pedido.' : null,
                          ),
                          if (orders.isEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 12),
                              child: Text(
                                'Todavía no tienes pedidos para seleccionar.',
                              ),
                            ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<String>(
                            key: ValueKey('return-product-$_session-$_orderId'),
                            initialValue: line?.productId,
                            isExpanded: true,
                            itemHeight: null,
                            decoration: accountInput(context, 'Producto'),
                            selectedItemBuilder: (_) => [
                              for (final l in order?.lines ?? <OrderLine>[])
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    l.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            items: [
                              for (final l in order?.lines ?? <OrderLine>[])
                                DropdownMenuItem(
                                  value: l.productId,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    child: Text(l.name),
                                  ),
                                ),
                            ],
                            onChanged: order == null
                                ? null
                                : (id) => setState(() {
                                    _productId = id;
                                    _quantity = 1;
                                  }),
                            validator: (_) =>
                                line == null ? 'Selecciona el producto.' : null,
                          ),
                          if (line != null) ...[
                            const SizedBox(height: 16),
                            Text(
                              'Cantidad',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: QuantitySelector(
                                value: _quantity.clamp(1, line.quantity),
                                max: line.quantity,
                                filled: true,
                                onChanged: (v) => setState(() => _quantity = v),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Compraste ${line.quantity} ${line.quantity == 1 ? 'unidad' : 'unidades'}.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    Text(
                      '2. ¿Qué necesitas?',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    AccountCard(
                      child: RadioGroup<ReturnType>(
                        groupValue: _type,
                        onChanged: (v) => setState(() => _type = v!),
                        child: Column(
                          children: [
                            for (final type in ReturnType.values)
                              RadioListTile<ReturnType>(
                                title: Text(type.label),
                                value: type,
                                contentPadding: EdgeInsets.zero,
                              ),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      '3. Motivo y descripción',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    AccountCard(
                      child: Column(
                        children: [
                          DropdownButtonFormField<String>(
                            key: ValueKey('return-reason-$_session'),
                            initialValue: _reason,
                            isExpanded: true,
                            itemHeight: null,
                            decoration: accountInput(context, 'Motivo'),
                            selectedItemBuilder: (_) => [
                              for (final r in returnReasons)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    r,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            items: [
                              for (final r in returnReasons)
                                DropdownMenuItem(
                                  value: r,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    child: Text(r),
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(() => _reason = v),
                            validator: (_) => _reason == null
                                ? 'Selecciona un motivo.'
                                : null,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            key: const Key('return-description'),
                            controller: _description,
                            minLines: 4,
                            maxLines: 8,
                            textCapitalization: TextCapitalization.sentences,
                            decoration:
                                accountInput(
                                  context,
                                  'Describe el problema',
                                ).copyWith(
                                  helperText:
                                      'Indica qué ocurrió y desde cuándo.',
                                  helperMaxLines: 2,
                                ),
                            validator: (v) => v?.trim().isNotEmpty == true
                                ? null
                                : 'Describe el inconveniente del producto.',
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '4. Fotos y videos',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Añade imágenes claras del producto, accesorios y problema.',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _picking
                              ? null
                              : () => _pick(EvidenceSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Galería'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _picking
                              ? null
                              : () => _pick(EvidenceSource.camera),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Cámara'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _picking
                              ? null
                              : () => _pick(EvidenceSource.video),
                          icon: const Icon(Icons.videocam_outlined),
                          label: const Text('Video'),
                        ),
                      ],
                    ),
                    if (_picking) const LinearProgressIndicator(),
                    const SizedBox(height: 12),
                    ReturnEvidenceGrid(
                      files: _files,
                      onRemove: (i) => setState(() => _files.removeAt(i)),
                    ),
                    const SizedBox(height: 20),
                    const ReturnInfo(
                      title: 'Revisión inicial',
                      message: 'Tu solicitud será revisada en un plazo máximo de 24 horas después de su envío. La selección de cambio o reembolso no implica su aprobación.',
                    ),
                    FilledButton(
                      key: const Key('review-return'),
                      onPressed: _picking || _reviewing
                          ? null
                          : () => _review(order, line),
                      child: const Text('Revisar solicitud'),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Puedes preparar un borrador. El envío estará disponible próximamente.',
                      style: theme.textTheme.bodySmall,
                      textAlign: TextAlign.center,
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
