class CustomerAddress {
  const CustomerAddress({
    required this.id,
    required this.department,
    required this.province,
    required this.district,
    required this.street,
    this.ubigeo,
    this.reference,
    this.contactName = '',
    this.contactPhone = '',
    this.isPrimary = false,
    this.hasCoverage = true,
    this.shippingCents,
    this.deliveryTime,
  });
  final String id;
  final String department;
  final String province;
  final String district;
  final String street;
  final String? ubigeo, reference, deliveryTime;
  final String contactName, contactPhone;
  final bool isPrimary, hasCoverage;
  final int? shippingCents;
  String get region => '$district, $province, $department';
  Map<String, dynamic> toJson() => {
    'id': id,
    'department': department,
    'province': province,
    'district': district,
    'street': street,
    'ubigeo': ubigeo,
    'reference': reference,
    'contactName': contactName,
    'contactPhone': contactPhone,
    'isPrimary': isPrimary,
    'hasCoverage': hasCoverage,
    'shippingCents': shippingCents,
    'deliveryTime': deliveryTime,
  };
  factory CustomerAddress.fromJson(Map<String, dynamic> json) =>
      CustomerAddress(
        id: json['id'] as String,
        department: json['department'] as String,
        province: json['province'] as String,
        district: json['district'] as String,
        street: json['street'] as String,
        ubigeo: json['ubigeo'] as String?,
        reference: json['reference'] as String?,
        contactName: json['contactName'] as String? ?? '',
        contactPhone: json['contactPhone'] as String? ?? '',
        isPrimary: json['isPrimary'] == true,
        hasCoverage: json['hasCoverage'] != false,
        shippingCents: json['shippingCents'] as int?,
        deliveryTime: json['deliveryTime'] as String?,
      );
}
