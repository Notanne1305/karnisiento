String normalizeCustomerMobile(String input) {
  final cleaned = input.trim().replaceAll(RegExp(r'[\s()\-]'), '');
  final String local;
  if (cleaned.startsWith('+63')) {
    local = '0${cleaned.substring(3)}';
  } else if (cleaned.startsWith('63')) {
    local = '0${cleaned.substring(2)}';
  } else {
    local = cleaned;
  }
  if (!RegExp(r'^09\d{9}$').hasMatch(local)) {
    throw const FormatException(
      'Enter a valid Philippine mobile number, such as 09171234567.',
    );
  }
  return local;
}

void validateCustomerDetails({
  required String name,
  required String mobile,
  required String address,
}) {
  if (name.trim().isEmpty) {
    throw const FormatException('Enter a customer name.');
  }
  normalizeCustomerMobile(mobile);
  if (address.trim().isEmpty) {
    throw const FormatException('Enter a customer address.');
  }
}
