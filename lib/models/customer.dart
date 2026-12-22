class Customer {
  const Customer({
    required this.id,
    required this.name,
    this.contact = '',
    this.address = '',
    this.notes = '',
    this.photoUrl,
    this.outstandingBalance = 0,
  });
  final String id;
  final String name;
  final String contact;
  final String address;
  final String notes;
  final String? photoUrl;
  final int outstandingBalance;

  factory Customer.fromMap(String id, Map<String, dynamic> data) => Customer(
    id: id,
    name: data['name'] as String? ?? 'Customer',
    contact:
        data['mobileNumber'] as String? ?? data['contact'] as String? ?? '',
    address: data['address'] as String? ?? '',
    notes: data['notes'] as String? ?? '',
    photoUrl: data['photoUrl'] as String?,
    outstandingBalance: (data['outstandingBalance'] as num?)?.toInt() ?? 0,
  );
}
