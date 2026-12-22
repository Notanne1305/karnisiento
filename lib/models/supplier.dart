class Supplier {
  const Supplier({
    required this.id,
    required this.name,
    this.contactInfo,
    this.isArchived = false,
  });

  final String id;
  final String name;
  final String? contactInfo;
  final bool isArchived;

  factory Supplier.fromMap(Map<String, dynamic> map) => Supplier(
    id: map['id'] as String,
    name: map['name'] as String? ?? '',
    contactInfo: map['contactInfo'] as String?,
    isArchived: map['isArchived'] as bool? ?? false,
  );
}
