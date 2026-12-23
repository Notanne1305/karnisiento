class Supplier {
  const Supplier({
    required this.id,
    required this.name,
    this.contactInfo,
    this.address = '',
    this.notes = '',
    this.photoUrl,
    this.isArchived = false,
  });

  final String id;
  final String name;
  final String? contactInfo;
  final String address;
  final String notes;
  final String? photoUrl;
  final bool isArchived;

  factory Supplier.fromMap(Map<String, dynamic> map) => Supplier(
    id: map['id'] as String,
    name: map['name'] as String? ?? '',
    contactInfo: map['contactInfo'] as String?,
    address: map['address'] as String? ?? '',
    notes: map['notes'] as String? ?? '',
    photoUrl: map['photoUrl'] as String?,
    isArchived: map['isArchived'] as bool? ?? false,
  );
}
