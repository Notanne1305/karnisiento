import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/utils/customer_validation.dart';

void main() {
  test('normalizes equivalent Philippine mobile numbers', () {
    expect(normalizeCustomerMobile('0917 123 4567'), '09171234567');
    expect(normalizeCustomerMobile('+63 917 123 4567'), '09171234567');
    expect(normalizeCustomerMobile('639171234567'), '09171234567');
  });

  test('rejects missing and invalid mobile numbers', () {
    for (final value in ['', ' ', '0917', '08171234567', 'not a number']) {
      expect(() => normalizeCustomerMobile(value), throwsFormatException);
    }
  });

  test('requires a name, mobile number and address', () {
    expect(
      () => validateCustomerDetails(
        name: '',
        mobile: '09171234567',
        address: 'Manila',
      ),
      throwsFormatException,
    );
    expect(
      () => validateCustomerDetails(name: 'Ana', mobile: '', address: 'Manila'),
      throwsFormatException,
    );
    expect(
      () => validateCustomerDetails(
        name: 'Ana',
        mobile: '09171234567',
        address: '',
      ),
      throwsFormatException,
    );
    expect(
      () => validateCustomerDetails(
        name: 'Ana',
        mobile: '09171234567',
        address: 'Manila',
      ),
      returnsNormally,
    );
  });
}
