import '../../../orders/domain/entities/customer_order.dart';

enum ReturnType {
  exchange('Cambio de producto'),
  refund('Devolución y reembolso');

  const ReturnType(this.label);
  final String label;
}

enum EvidenceSource { gallery, camera, video }

const returnReasons = [
  'Producto defectuoso',
  'Producto dañado',
  'Producto incompleto',
  'Producto diferente al solicitado',
  'No funciona correctamente',
  'Faltan accesorios',
  'Cambio por preferencia personal',
  'Otro motivo',
];

class ReturnEvidence {
  const ReturnEvidence({
    required this.path,
    required this.name,
    required this.bytes,
    this.video = false,
  });
  final String path, name;
  final int bytes;
  final bool video;
}

abstract interface class ReturnEvidencePicker {
  Future<ReturnEvidence?> pick(EvidenceSource source);
}

/// Local interface draft. This is neither an API request nor an approved RMA.
class ReturnDraft {
  ReturnDraft({
    required this.id,
    required this.orderId,
    required this.product,
    required this.quantity,
    required this.type,
    required this.reason,
    required this.description,
    required this.createdAt,
    required List<ReturnEvidence> evidence,
  }) : evidence = List.unmodifiable(evidence);
  final String id, orderId, reason, description;
  final OrderLine product;
  final int quantity;
  final ReturnType type;
  final DateTime createdAt;
  final List<ReturnEvidence> evidence;
}
