import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../domain/entities/return_draft.dart';
import '../widgets/return_evidence_grid.dart';
import '../widgets/return_widgets.dart';
import 'return_form_page.dart';
import 'return_process_page.dart';

class ReturnReviewPage extends StatefulWidget {
  const ReturnReviewPage({
    super.key,
    required this.draft,
    required this.sessionVersion,
  });
  final ReturnDraft draft;
  final int sessionVersion;
  @override
  State<ReturnReviewPage> createState() => _ReturnReviewPageState();
}

class _ReturnReviewPageState extends State<ReturnReviewPage> {
  bool _saved = false;
  void _save() {
    if (_saved) return;
    final store = ShopScope.of(context).returnDrafts;
    if (store == null) return;
    try {
      store.save(widget.draft, sessionVersion: widget.sessionVersion);
      _saved = true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Borrador guardado en esta sesión. Aún no se ha enviado.',
          ),
        ),
      );
      Navigator.pop(context, true);
    } on StateError catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ShopScope.of(context).returnDrafts;
    final valid =
        store?.authenticated == true &&
        store?.sessionVersion == widget.sessionVersion;
    return AccountPage(
      title: 'Revisar solicitud',
      children: [
        if (!valid)
          const ReturnInfo(
            title: 'Tu sesión cambió',
            message:
                'Vuelve a iniciar sesión y prepara nuevamente la solicitud.',
          )
        else ...[
          const ReturnInfo(
            title: 'Revisa los datos',
            message:
                'Confirma el pedido, producto y motivo antes de continuar.',
          ),
          ReturnDraftContent(draft: widget.draft),
          const SizedBox(height: 12),
          const FilledButton(onPressed: null, child: Text('Enviar solicitud')),
          const SizedBox(height: 8),
          const Text(
            'El envío estará disponible próximamente. Tu código RMA se asignará después de enviar la solicitud.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            key: const Key('save-return-draft'),
            onPressed: _saved ? null : _save,
            child: const Text('Guardar borrador'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Volver a editar'),
          ),
        ],
      ],
    );
  }
}

class ReturnDraftDetailPage extends StatelessWidget {
  const ReturnDraftDetailPage({super.key, required this.draftId});
  final String draftId;
  @override
  Widget build(BuildContext context) {
    final store = ShopScope.of(context).returnDrafts;
    final draft = store?.drafts.where((d) => d.id == draftId).firstOrNull;
    return AccountPage(
      title: 'Detalle de la solicitud',
      children: [
        if (draft == null || store?.authenticated != true)
          const EmptyState(
            icon: Icons.assignment_outlined,
            title: 'Borrador no disponible',
            message:
                'Los borradores se conservan únicamente durante tu sesión.',
          )
        else ...[
          const ReturnBadge(label: 'Borrador · sin enviar'),
          const SizedBox(height: 16),
          ReturnDraftContent(draft: draft),
          const ReturnInfo(
            title: 'Aún no se ha registrado',
            message: 'No se ha generado un código RMA ni se han enviado tus evidencias a Ciber-Max.',
          ),
          FilledButton(
            onPressed: () =>
                openShopPage<bool>(context, ReturnFormPage(draft: draft)),
            child: const Text('Editar borrador'),
          ),
          TextButton(
            onPressed: () =>
                openShopPage<void>(context, const ReturnProcessPage()),
            child: const Text('Conocer el seguimiento'),
          ),
        ],
      ],
    );
  }
}

class ReturnDraftContent extends StatelessWidget {
  const ReturnDraftContent({super.key, required this.draft});
  final ReturnDraft draft;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ReturnProductSummary(draft: draft),
      AccountCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ReturnField('Código RMA', 'Pendiente de envío'),
            ReturnField(
              'Fecha del borrador',
              accountDateTime(context, draft.createdAt),
            ),
            ReturnField('Tipo de solicitud', draft.type.label),
            ReturnField('Motivo', draft.reason),
            ReturnField('Descripción', draft.description),
          ],
        ),
      ),
      Text(
        'Evidencias (${draft.evidence.length})',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 12),
      if (draft.evidence.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: Text('No adjuntaste fotos o videos.'),
        )
      else
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: ReturnEvidenceGrid(files: draft.evidence),
        ),
    ],
  );
}
