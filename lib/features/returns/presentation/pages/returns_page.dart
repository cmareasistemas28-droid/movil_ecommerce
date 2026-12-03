import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../../../shared/widgets/source_image.dart';
import '../../../auth/presentation/pages/login_page.dart';
import '../../domain/entities/return_draft.dart';
import '../widgets/return_widgets.dart';
import 'return_form_page.dart';
import 'return_review_page.dart';
import 'return_process_page.dart';

class ReturnsPage extends StatefulWidget {
  const ReturnsPage({super.key});
  @override
  State<ReturnsPage> createState() => _ReturnsPageState();
}

class _ReturnsPageState extends State<ReturnsPage> {
  int _filter = 0;
  @override
  Widget build(BuildContext context) {
    final store = ShopScope.of(context).returnDrafts;
    final List<ReturnDraft> drafts = _filter < 2
        ? store?.drafts ?? const []
        : const [];
    final theme = Theme.of(context);
    return AccountPage(
      title: 'Cambios y devoluciones',
      children: [
        if (store?.authenticated != true)
          EmptyState(
            icon: Icons.person_outline_rounded,
            title: 'Inicia sesión para continuar',
            message:
                'Accede a tu cuenta para gestionar tus cambios y devoluciones.',
            action: FilledButton(
              onPressed: () => openShopPage<bool>(context, const LoginPage()),
              child: const Text('Iniciar sesión'),
            ),
          )
        else ...[
          Text('Estamos para ayudarte', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            'Prepara una solicitud y consulta cómo será su seguimiento.',
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const Key('new-return'),
            onPressed: () =>
                openShopPage<bool>(context, const ReturnFormPage()),
            icon: const Icon(Icons.assignment_return_outlined),
            label: const Text('Solicitar cambio o devolución'),
          ),
          TextButton.icon(
            onPressed: () =>
                openShopPage<void>(context, const ReturnProcessPage()),
            icon: const Icon(Icons.route_outlined, size: 20),
            label: const Text('¿Cómo funciona?'),
          ),
          const SizedBox(height: 12),
          const ReturnInfo(
            title: 'Tus borradores',
            message: 'Puedes preparar los datos y las evidencias. Los borradores se conservan en esta sesión y todavía no se envían a Ciber-Max.',
          ),
          Text('Mis solicitudes', style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < 4; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        const [
                          'Todos',
                          'Borradores',
                          'En proceso',
                          'Finalizadas',
                        ][i],
                      ),
                      selected: _filter == i,
                      onSelected: (_) => setState(() => _filter = i),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (drafts.isEmpty)
            EmptyState(
              icon: Icons.assignment_return_outlined,
              title: _filter < 2
                  ? 'Prepara tu primera solicitud'
                  : 'Seguimiento de solicitudes',
              message: _filter < 2
                  ? 'Selecciona un pedido, cuéntanos qué ocurrió y añade tus evidencias.'
                  : 'El historial y los estados estarán disponibles cuando se habilite el envío de solicitudes.',
            ),
          for (final draft in drafts)
            AccountCard(
              key: ValueKey(draft.id),
              child: InkWell(
                onTap: () => openShopPage<void>(
                  context,
                  ReturnDraftDetailPage(draftId: draft.id),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SourceImage(
                          source: draft.product.imageAsset,
                          width: 60,
                          height: 64,
                          excludeFromSemantics: true,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                draft.product.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Pedido ${draft.orderId}',
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                draft.type.label,
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                accountDate(context, draft.createdAt),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const ReturnBadge(label: 'Borrador'),
                        TextButton(
                          onPressed: () => openShopPage<void>(
                            context,
                            ReturnDraftDetailPage(draftId: draft.id),
                          ),
                          child: const Text('Ver detalle'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}
