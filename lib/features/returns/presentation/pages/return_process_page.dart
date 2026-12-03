import 'package:flutter/material.dart';

import '../../../../shared/widgets/account_layout.dart';
import '../widgets/return_widgets.dart';

/// Explains the visual journey; it is not the status of a submitted request.
class ReturnProcessPage extends StatelessWidget {
  const ReturnProcessPage({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final documents = [
      'Acta de conformidad',
      'Acta de observación',
      'Nota de crédito electrónica',
      'Comprobante actualizado',
      'Constancia de reembolso',
    ];
    return AccountPage(
      title: 'Seguimiento y resolución',
      children: [
        Text('Así será tu proceso', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 12),
        const Text(
          'La ruta depende del resultado de la revisión, la evaluación del producto y la modalidad que indique Ciber-Max.',
        ),
        const SizedBox(height: 20),
        _step(
          context,
          '1',
          'Solicitud y revisión',
          'Hasta 24 horas desde el envío',
          Icons.assignment_outlined,
          [
            const Text(
              'Al enviarse se asignará un código RMA para identificar la solicitud.',
            ),
            const SizedBox(height: 12),
            const Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ReturnBadge(label: 'Registrada'),
                ReturnBadge(label: 'En revisión', color: Color(0xFF1565C0)),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Si se acepta, recibirás las indicaciones para entregar el producto. Si se rechaza, podrás consultar el motivo, el sustento y la fecha de respuesta.',
            ),
          ],
        ),
        _step(
          context,
          '2',
          'Retorno del producto',
          'La modalidad será indicada por Ciber-Max',
          Icons.local_shipping_outlined,
          [
            Text('Entrega en tienda', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            const Text(
              'Jr. Loreto N.° 498, Huancayo. Lleva el producto, tu código RMA y la documentación que se solicite.',
            ),
            const SizedBox(height: 16),
            Text('Courier o agencia', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            const Text(
              'Aquí se mostrarán la agencia asignada, la dirección de destino, las instrucciones, el seguimiento y la confirmación de recepción.',
            ),
          ],
        ),
        _step(
          context,
          '3',
          'Evaluación técnica',
          'Hasta 72 horas desde la recepción física',
          Icons.fact_check_outlined,
          [
            const Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ReturnBadge(label: 'Producto recibido'),
                ReturnBadge(label: 'En evaluación', color: Color(0xFF6A1B9A)),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'La evaluación conforme permitirá continuar con la resolución. Si no es conforme, se mostrará el motivo, el acta de observación y las instrucciones para recuperar tu producto.',
            ),
          ],
        ),
        Text('Documentos de la solicitud', style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        AccountCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Podrás consultar y descargar los documentos que estén disponibles.',
              ),
              const SizedBox(height: 8),
              for (final document in documents)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined),
                  title: Text(document),
                  trailing: IconButton(
                    onPressed: null,
                    tooltip: 'Disponible cuando se emita el documento',
                    icon: const Icon(Icons.file_download_outlined),
                  ),
                ),
            ],
          ),
        ),
        Text('Posibles resoluciones', style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        AccountCard(
          child: Column(
            children: [
              const ExpansionTile(
                key: PageStorageKey('return-resolution-refund'),
                tilePadding: EdgeInsets.zero,
                leading: Icon(Icons.payments_outlined),
                title: Text('Reembolso'),
                subtitle: Text('Hasta 7 días hábiles'),
                children: [
                  Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: Text(
                      'Se mostrarán el importe aprobado, el medio de pago original, el estado, la fecha de procesamiento y la constancia. El reembolso corresponde al mismo medio de pago y titular de la compra.',
                    ),
                  ),
                ],
              ),
              const ExpansionTile(
                key: PageStorageKey('return-resolution-store'),
                tilePadding: EdgeInsets.zero,
                leading: Icon(Icons.storefront_outlined),
                title: Text('Cambio en tienda'),
                subtitle: Text('Hasta 2 días hábiles, según disponibilidad'),
                children: [
                  Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: Text(
                      'Podrás consultar el producto de reemplazo, el código RMA, la disponibilidad para recogerlo en Jr. Loreto N.° 498, Huancayo, el comprobante actualizado y la entrega. La atención puede ser inmediata en mostrador.',
                    ),
                  ),
                ],
              ),
              const ExpansionTile(
                key: PageStorageKey('return-resolution-courier'),
                tilePadding: EdgeInsets.zero,
                leading: Icon(Icons.local_shipping_outlined),
                title: Text('Cambio por courier'),
                subtitle: Text('Despacho en hasta 5 días hábiles'),
                children: [
                  Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: Text(
                      'Aquí estarán el producto de reemplazo, los datos del envío, el seguimiento del despacho, el comprobante actualizado y la confirmación de entrega.',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const ReturnInfo(
          title: 'Avisos de tu solicitud',
          message: 'Cuando se habilite el servicio, los avisos de revisión, recepción, evaluación y resolución se mostrarán en Notificaciones.',
          icon: Icons.notifications_outlined,
        ),
        const ReturnInfo(
          title: '¿Necesitas ayuda?',
          message: 'Consulta con Ciber-Max indicando tu pedido y, cuando esté disponible, tu código RMA. También puedes acercarte a Jr. Loreto N.° 498, Huancayo.',
          icon: Icons.support_agent_outlined,
        ),
      ],
    );
  }

  Widget _step(
    BuildContext context,
    String number,
    String title,
    String subtitle,
    IconData icon,
    List<Widget> children,
  ) => AccountCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Text(
                number,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            Icon(
              icon,
              size: 22,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ],
        ),
        const SizedBox(height: 16),
        ...children,
      ],
    ),
  );
}
