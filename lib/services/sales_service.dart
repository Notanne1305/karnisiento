import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:karnisiento/models/inventory_log.dart';
import 'package:karnisiento/models/customer.dart';
import 'package:karnisiento/models/transaction.dart';
import 'package:karnisiento/services/firestore_paths.dart';
import 'package:karnisiento/utils/customer_validation.dart';
import 'package:karnisiento/utils/stock_fifo.dart';
import 'package:karnisiento/models/outstanding_payment_receipt.dart';
import 'package:karnisiento/models/sales_log_entry.dart';

import 'dart:async';

class SalesService {
  SalesService({required this.paths});

  final FirestorePaths paths;
  FirebaseFirestore get _firestore => paths.firestore;

  static List<
    ({
      String lotId,
      double quantity,
      int pricePerKgCentavos,
      int costBasisPerKgCentavos,
    })
  >
  allocateFifo({
    required double quantity,
    required List<
      ({
        String lotId,
        double remainingKg,
        int pricePerKgCentavos,
        int costBasisPerKgCentavos,
        DateTime? deliveryDate,
        DateTime? createdAt,
        String? batchCode,
      })
    >
    lots,
  }) {
    final ordered = [...lots]
      ..sort(
        (a, b) => compareFifoLots(
          aDeliveryDate: a.deliveryDate,
          aCreatedAt: a.createdAt,
          aCode: a.batchCode ?? a.lotId,
          aId: a.lotId,
          bDeliveryDate: b.deliveryDate,
          bCreatedAt: b.createdAt,
          bCode: b.batchCode ?? b.lotId,
          bId: b.lotId,
        ),
      );
    var remaining = quantity;
    final allocations =
        <
          ({
            String lotId,
            double quantity,
            int pricePerKgCentavos,
            int costBasisPerKgCentavos,
          })
        >[];
    for (final lot in ordered) {
      if (remaining <= 0) break;
      final taken = lot.remainingKg < remaining ? lot.remainingKg : remaining;
      if (taken <= 0) continue;
      allocations.add((
        lotId: lot.lotId,
        quantity: taken,
        pricePerKgCentavos: lot.pricePerKgCentavos,
        costBasisPerKgCentavos: lot.costBasisPerKgCentavos,
      ));
      remaining -= taken;
    }
    if (remaining > 1e-9) {
      throw StateError('There is not enough stock to complete this sale.');
    }
    return allocations;
  }

  static List<
    ({
      String lotId,
      int pieces,
      double estimatedWeightKg,
      int pricePerKgCentavos,
      int costBasisPerKgCentavos,
    })
  >
  allocateFifoPieces({
    required int pieces,
    required List<
      ({
        String lotId,
        int remainingPieces,
        double? avgKgPerPiece,
        int pricePerKgCentavos,
        int costBasisPerKgCentavos,
        DateTime? deliveryDate,
        DateTime? createdAt,
        String? batchCode,
      })
    >
    lots,
  }) {
    final ordered = [...lots]
      ..sort(
        (a, b) => compareFifoLots(
          aDeliveryDate: a.deliveryDate,
          aCreatedAt: a.createdAt,
          aCode: a.batchCode ?? a.lotId,
          aId: a.lotId,
          bDeliveryDate: b.deliveryDate,
          bCreatedAt: b.createdAt,
          bCode: b.batchCode ?? b.lotId,
          bId: b.lotId,
        ),
      );
    var piecesLeft = pieces;
    final allocations =
        <
          ({
            String lotId,
            int pieces,
            double estimatedWeightKg,
            int pricePerKgCentavos,
            int costBasisPerKgCentavos,
          })
        >[];
    for (final lot in ordered) {
      if (piecesLeft == 0) break;
      if (lot.remainingPieces <= 0) continue;
      final average = lot.avgKgPerPiece;
      if (average == null || !average.isFinite || average <= 0) {
        throw StateError(
          'Set an average weight per piece for every stock lot before selling pieces.',
        );
      }
      final taken = lot.remainingPieces < piecesLeft
          ? lot.remainingPieces
          : piecesLeft;
      allocations.add((
        lotId: lot.lotId,
        pieces: taken,
        estimatedWeightKg: taken * average,
        pricePerKgCentavos: lot.pricePerKgCentavos,
        costBasisPerKgCentavos: lot.costBasisPerKgCentavos,
      ));
      piecesLeft -= taken;
    }
    if (piecesLeft > 0) {
      throw StateError('There is not enough stock to complete this sale.');
    }
    return allocations;
  }

  String get _userId => paths.uid;

  Stream<List<Customer>> watchCustomers() => paths.customers().snapshots().map(
    (snapshot) =>
        snapshot.docs
            .where((doc) => doc.data()['isArchived'] != true)
            .map((doc) => Customer.fromMap(doc.id, doc.data()))
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          ),
  );

  Stream<List<Customer>> watchArchivedCustomers() => paths
      .customers()
      .where('isArchived', isEqualTo: true)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs
                .map((doc) => Customer.fromMap(doc.id, doc.data()))
                .toList()
              ..sort(
                (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
              ),
      );

  Future<void> _checkCustomerHasNoPendingSales(String id) async {
    final sales = await paths
        .transactions()
        .where('customerId', isEqualTo: id)
        .get();
    if (sales.docs.any(
      (doc) => ((doc.data()['balanceCentavos'] as num?) ?? 0) > 0,
    )) {
      throw StateError(
        'Settle this customer’s outstanding transactions first.',
      );
    }
  }

  Future<void> archiveCustomer(String id) async {
    await _checkCustomerHasNoPendingSales(id);
    await _firestore.runTransaction((tx) async {
      final ref = paths.customer(id);
      final customer = await tx.get(ref);
      if (!customer.exists) throw StateError('Customer not found.');
      if (((customer.data()?['outstandingBalance'] as num?) ?? 0) > 0) {
        throw StateError(
          'Settle this customer’s outstanding transactions first.',
        );
      }
      tx.update(ref, {
        'isArchived': true,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedByUserId': _userId,
      });
    });
  }

  Future<void> restoreCustomer(String id) => paths.customer(id).update({
    'isArchived': false,
    'updatedAt': FieldValue.serverTimestamp(),
    'updatedByUserId': _userId,
  });

  Future<void> deleteArchivedCustomer(
    String id, {
    bool requireArchived = true,
  }) async {
    await _checkCustomerHasNoPendingSales(id);
    await _firestore.runTransaction((tx) async {
      final ref = paths.customer(id);
      final customer = await tx.get(ref);
      if (!customer.exists) throw StateError('Customer not found.');
      final data = customer.data()!;
      if (requireArchived && data['isArchived'] != true) {
        throw StateError('Archive the customer first.');
      }
      if (((data['outstandingBalance'] as num?) ?? 0) > 0) {
        throw StateError(
          'Settle this customer’s outstanding transactions first.',
        );
      }
      final value = data['mobileNumber'] ?? data['contact'];
      String? mobile;
      if (value is String) {
        try {
          mobile = normalizeCustomerMobile(value);
        } on FormatException {
          // Older records may not have a valid mobile number.
        }
      }
      DocumentSnapshot<Map<String, dynamic>>? reservation;
      if (mobile != null) {
        reservation = await tx.get(paths.customerMobileNumbers().doc(mobile));
      }
      if (reservation != null && reservation.data()?['customerId'] == id) {
        tx.delete(reservation.reference);
      }
      tx.delete(ref);
    });
  }

  Future<String> createCustomer({
    required String name,
    String contact = '',
    String address = '',
    String notes = '',
    String? photoUrl,
  }) async {
    validateCustomerDetails(name: name, mobile: contact, address: address);
    final mobile = normalizeCustomerMobile(contact);
    await _checkExistingCustomerMobile(mobile);
    final ref = paths.customers().doc();
    final mobileRef = paths.customerMobileNumbers().doc(mobile);
    await _firestore.runTransaction((tx) async {
      final existing = await tx.get(mobileRef);
      if (existing.exists) {
        throw const FormatException(
          'This mobile number is already used by another customer.',
        );
      }
      tx.set(mobileRef, {'customerId': ref.id});
      tx.set(ref, {
        'name': name.trim(),
        'contact': mobile,
        'mobileNumber': mobile,
        'address': address.trim(),
        'notes': notes.trim(),
        'photoUrl': ?photoUrl,
        'outstandingBalance': 0,
        'isArchived': false,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedByUserId': _userId,
      });
    });
    return ref.id;
  }

  Future<void> _checkExistingCustomerMobile(
    String mobile, {
    String? exceptId,
  }) async {
    final customers = await paths.customers().get();
    for (final doc in customers.docs) {
      if (doc.id == exceptId) continue;
      final value = doc.data()['mobileNumber'] ?? doc.data()['contact'];
      if (value is! String) continue;
      String normalized;
      try {
        normalized = normalizeCustomerMobile(value);
      } on FormatException {
        continue;
      }
      if (normalized == mobile) {
        throw const FormatException(
          'This mobile number is already used by another customer.',
        );
      }
    }
  }

  Future<void> updateCustomerDetails({
    required String id,
    required String name,
    required String contact,
    required String address,
    required String notes,
    String? photoUrl,
  }) async {
    validateCustomerDetails(name: name, mobile: contact, address: address);
    final mobile = normalizeCustomerMobile(contact);
    await _checkExistingCustomerMobile(mobile, exceptId: id);
    final customerRef = paths.customer(id);
    final mobileRef = paths.customerMobileNumbers().doc(mobile);
    await _firestore.runTransaction((tx) async {
      final customer = await tx.get(customerRef);
      final reservation = await tx.get(mobileRef);
      if (!customer.exists) throw StateError('Customer not found.');
      if (reservation.exists && reservation.data()?['customerId'] != id) {
        throw const FormatException(
          'This mobile number is already used by another customer.',
        );
      }
      final oldValue =
          customer.data()?['mobileNumber'] ?? customer.data()?['contact'];
      String? oldMobile;
      if (oldValue is String) {
        try {
          oldMobile = normalizeCustomerMobile(oldValue);
        } on FormatException {
          // Older records may have an empty or invalid contact.
        }
      }
      DocumentSnapshot<Map<String, dynamic>>? oldReservation;
      if (oldMobile != null && oldMobile != mobile) {
        oldReservation = await tx.get(
          paths.customerMobileNumbers().doc(oldMobile),
        );
      }
      if (oldReservation != null &&
          oldReservation.data()?['customerId'] == id) {
        tx.delete(oldReservation.reference);
      }
      tx.set(mobileRef, {'customerId': id});
      tx.update(customerRef, {
        'name': name.trim(),
        'contact': mobile,
        'mobileNumber': mobile,
        'address': address.trim(),
        'notes': notes.trim(),
        'photoUrl': ?photoUrl,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedByUserId': _userId,
      });
    });
  }

  Future<void> updateCustomerPhoto(String id, String? photoUrl) =>
      paths.customer(id).update({
        'photoUrl': photoUrl ?? FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedByUserId': _userId,
      });

  Future<OutstandingPaymentReceipt> recordOutstandingPayment({
    required String transactionId,
    required int amountCentavos,
    required String method,
    int? cashReceivedCentavos,
    String? reference,
    String? photoUrl,
  }) async {
    if (amountCentavos <= 0 || !{'Cash', 'GCash'}.contains(method)) {
      throw ArgumentError('Enter a valid payment amount and method.');
    }
    final saleRef = paths.transaction(transactionId);
    final paymentRef = paths.payments().doc();
    final allocationRef = paths.paymentAllocations().doc();
    if (cashReceivedCentavos != null &&
        (method != 'Cash' || cashReceivedCentavos < amountCentavos)) {
      throw ArgumentError('Invalid cash received.');
    }
    final date = DateTime.now();
    return _firestore.runTransaction((tx) async {
      final sale = await tx.get(saleRef);
      if (!sale.exists) throw StateError('Transaction not found.');
      final data = sale.data()!;
      if (data['status'] == 'voided' || data['status'] == 'cancelled') {
        throw StateError('This transaction cannot receive payments.');
      }
      final balance = (data['balanceCentavos'] as num?)?.toInt() ?? 0;
      final paid = (data['amountPaidCentavos'] as num?)?.toInt() ?? 0;
      if (amountCentavos > balance) {
        throw StateError('Payment exceeds the outstanding balance.');
      }
      final customerId = data['customerId'] as String?;
      DocumentSnapshot<Map<String, dynamic>>? customer;
      if (customerId != null && customerId.isNotEmpty) {
        customer = await tx.get(paths.customer(customerId));
        if (!customer.exists) throw StateError('Customer not found.');
      }
      final remaining = balance - amountCentavos;
      final now = Timestamp.fromDate(date);
      tx.update(saleRef, {
        'checkoutPaidCentavos': data['checkoutPaidCentavos'] ?? paid,
        'amountPaidCentavos': paid + amountCentavos,
        'balanceCentavos': remaining,
        'status': remaining == 0 ? 'paid' : 'partial',
        'updatedAt': now,
        'updatedByUserId': _userId,
      });
      if (customer != null) {
        tx.update(customer.reference, {
          'outstandingBalance': FieldValue.increment(-amountCentavos),
        });
      }
      tx.set(paymentRef, {
        'transactionId': transactionId,
        'customerId': ?customerId,
        'customerName': data['customerName'] as String? ?? 'Walk-in',
        'remainingCentavos': remaining,
        'amountCentavos': amountCentavos,
        'method': method,
        'cashReceivedCentavos': ?cashReceivedCentavos,
        'reference': ?reference,
        'photoUrl': ?photoUrl,
        'type': 'debt_payment',
        'date': now,
        'createdByUserId': _userId,
      });
      tx.set(allocationRef, {
        'paymentId': paymentRef.id,
        'transactionId': transactionId,
        'amountCentavos': amountCentavos,
        'date': now,
      });
      return OutstandingPaymentReceipt(
        id: paymentRef.id,
        transactionId: transactionId,
        customerName: data['customerName'] as String? ?? 'Walk-in',
        amountCentavos: amountCentavos,
        remainingCentavos: remaining,
        method: method,
        date: date,
        cashReceivedCentavos: cashReceivedCentavos,
        reference: reference,
        photoUrl: photoUrl,
      );
    });
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchTransactions() =>
      paths.transactions().orderBy('date', descending: true).snapshots();

  Stream<List<SalesLogEntry>> watchSalesLog({String? customerId}) {
    final salesQuery = customerId == null
        ? paths.transactions()
        : paths.transactions().where('customerId', isEqualTo: customerId);
    final paymentsQuery = customerId == null
        ? paths.payments().where('type', isEqualTo: 'debt_payment')
        : paths.payments().where('customerId', isEqualTo: customerId);
    return Stream.multi((controller) {
      List<SalesLogEntry>? sales;
      List<SalesLogEntry>? payments;
      Map<String, String?> customerPhotos = const {};
      void emit() {
        if (sales == null || payments == null) return;
        final salesById = {for (final sale in sales!) sale.id: sale.data};
        String? photoFor(String? customerId) {
          final id = customerId?.trim();
          return id == null || id.isEmpty ? null : customerPhotos[id];
        }

        final enrichedSales = sales!.map((sale) {
          final customerId = sale.data['customerId'] as String?;
          return SalesLogEntry(
            id: sale.id,
            data: sale.data,
            isDebtPayment: false,
            customerPhotoUrl: photoFor(customerId),
          );
        });
        final enrichedPayments = payments!.map((payment) {
          final sale = salesById[payment.data['transactionId']];
          final customerId =
              (payment.data['customerId'] as String?)?.trim().isNotEmpty == true
              ? payment.data['customerId'] as String?
              : sale?['customerId'] as String?;
          return SalesLogEntry(
            id: payment.id,
            isDebtPayment: true,
            data: {
              ...payment.data,
              'customerId': ?customerId,
              'customerName':
                  payment.data['customerName'] ?? sale?['customerName'],
            },
            customerPhotoUrl: photoFor(customerId),
          );
        });
        final entries = [...enrichedSales, ...enrichedPayments]
          ..sort(
            (a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)),
          );
        controller.add(entries);
      }

      final saleSub = salesQuery.snapshots().listen((snapshot) {
        sales = snapshot.docs
            .map(
              (doc) => SalesLogEntry(
                id: doc.id,
                data: doc.data(),
                isDebtPayment: false,
              ),
            )
            .toList();
        emit();
      }, onError: controller.addError);
      final paymentSub = paymentsQuery.snapshots().listen((snapshot) {
        payments = snapshot.docs
            .where((doc) => doc.data()['type'] == 'debt_payment')
            .map(
              (doc) => SalesLogEntry(
                id: doc.id,
                data: doc.data(),
                isDebtPayment: true,
              ),
            )
            .toList();
        emit();
      }, onError: controller.addError);
      final customerSub = paths.customers().snapshots().listen((snapshot) {
        customerPhotos = {
          for (final doc in snapshot.docs)
            doc.id: (doc.data()['photoUrl'] as String?)?.trim(),
        };
        emit();
      }, onError: controller.addError);
      controller.onCancel = () async {
        await saleSub.cancel();
        await paymentSub.cancel();
        await customerSub.cancel();
      };
    });
  }

  Future<OutstandingPaymentReceipt> getDebtPaymentReceipt(String id) async {
    final payment = await paths.payment(id).get();
    if (!payment.exists) throw StateError('Payment not found.');
    final data = payment.data()!;
    final transactionId = data['transactionId'] as String? ?? '';
    String? customerName = data['customerName'] as String?;
    if (customerName == null && transactionId.isNotEmpty) {
      customerName =
          (await paths.transaction(transactionId).get()).data()?['customerName']
              as String?;
    }
    final date = data['date'];
    return OutstandingPaymentReceipt(
      id: id,
      transactionId: transactionId,
      customerName: customerName ?? 'Walk-in',
      amountCentavos: (data['amountCentavos'] as num?)?.toInt() ?? 0,
      remainingCentavos: (data['remainingCentavos'] as num?)?.toInt(),
      method: data['method'] as String? ?? 'Not recorded',
      date: date is Timestamp ? date.toDate() : DateTime.now(),
      cashReceivedCentavos: (data['cashReceivedCentavos'] as num?)?.toInt(),
      reference: data['reference'] as String?,
      photoUrl: data['photoUrl'] as String?,
    );
  }

  Stream<Customer?> watchCustomer(String id) => paths
      .customer(id)
      .snapshots()
      .map((doc) => doc.exists ? Customer.fromMap(doc.id, doc.data()!) : null);

  Stream<QuerySnapshot<Map<String, dynamic>>> watchCustomerTransactions(
    String id,
  ) => paths.transactions().where('customerId', isEqualTo: id).snapshots();

  Future<SaleReceipt> getReceipt(String id) async {
    final sale = await paths.transactions().doc(id).get();
    if (!sale.exists) throw StateError('Transaction not found.');
    final data = sale.data()!;
    final items = await paths
        .transactionItems()
        .where('transactionId', isEqualTo: id)
        .get();
    final date = data['date'];
    final dueDate = data['paymentDueDate'];
    return SaleReceipt(
      transactionId: id,
      items: items.docs
          .map((doc) => TransactionItem.fromMap(doc.data()))
          .toList(),
      totalCentavos: (data['totalCentavos'] as num?)?.toInt() ?? 0,
      amountPaidCentavos: (data['amountPaidCentavos'] as num?)?.toInt() ?? 0,
      customerName: data['customerName'] as String?,
      paymentMethod: data['paymentMethod'] as String?,
      cashReceivedCentavos: (data['cashReceivedCentavos'] as num?)?.toInt(),
      paymentReference: data['paymentReference'] as String?,
      paymentPhotoUrl: data['paymentPhotoUrl'] as String?,
      date: date is Timestamp ? date.toDate() : null,
      paymentDueDate: dueDate is Timestamp ? dueDate.toDate() : null,
    );
  }

  Future<void> assignCustomer(String transactionId, String customerId) async {
    await _firestore.runTransaction((tx) async {
      final saleRef = paths.transactions().doc(transactionId);
      final customerRef = paths.customer(customerId);
      final sale = await tx.get(saleRef);
      final customer = await tx.get(customerRef);
      if (!sale.exists ||
          !customer.exists ||
          customer.data()?['isArchived'] == true) {
        throw StateError('Transaction or customer is unavailable.');
      }
      final data = sale.data()!;
      if ((data['customerId'] as String? ?? '').isNotEmpty) {
        throw StateError('This transaction already has a customer.');
      }
      final balance = (data['balanceCentavos'] as num?)?.toInt() ?? 0;
      tx.update(saleRef, {
        'customerId': customerId,
        'customerName': customer.data()!['name'],
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedByUserId': _userId,
      });
      if (balance > 0) {
        tx.update(customerRef, {
          'outstandingBalance': FieldValue.increment(balance),
        });
      }
    });
  }

  Future<SaleReceipt> completeTransaction({
    required List<TransactionItem> items,
    required int amountPaidCentavos,
    String? customerId,
    String paymentMethod = 'Cash',
    DateTime? paymentDueDate,
    int? cashReceivedCentavos,
    String? paymentReference,
    String? paymentPhotoUrl,
  }) async {
    if (items.isEmpty ||
        items.any(
          (item) =>
              !item.quantity.isFinite ||
              item.quantity <= 0 ||
              item.pricePerKgCentavos < 0 ||
              item.productId.isEmpty ||
              !{'kg', 'pc', 'pcs'}.contains(item.sellUnit) ||
              (item.sellUnit != 'kg' && item.quantity % 1 != 0),
        )) {
      throw ArgumentError(
        'Add valid products, quantities, and per-kilogram selling prices.',
      );
    }

    if (amountPaidCentavos < 0) {
      throw ArgumentError('Amount paid cannot be negative.');
    }
    final transactionDate = DateTime.now();
    if (paymentDueDate != null &&
        DateTime(
          paymentDueDate.year,
          paymentDueDate.month,
          paymentDueDate.day,
        ).isBefore(
          DateTime(
            transactionDate.year,
            transactionDate.month,
            transactionDate.day,
          ),
        )) {
      throw ArgumentError(
        'Payment due date cannot be before the transaction date.',
      );
    }

    final userId = _userId;
    final transactionReference = paths.transactions().doc();
    final productIds = items.map((item) => item.productId).toSet();

    final batchReferencesByProduct =
        <String, List<DocumentReference<Map<String, dynamic>>>>{};
    for (final productId in productIds) {
      final query = await paths
          .batches()
          .where('productId', isEqualTo: productId)
          .where('isArchived', isEqualTo: false)
          .get();
      batchReferencesByProduct[productId] = query.docs
          .map((document) => document.reference)
          .toList();
    }

    final receipt = await _firestore.runTransaction<SaleReceipt>((
      transaction,
    ) async {
      DocumentSnapshot<Map<String, dynamic>>? customerSnapshot;
      if (customerId != null && customerId.isNotEmpty) {
        customerSnapshot = await transaction.get(paths.customer(customerId));
        if (!customerSnapshot.exists ||
            customerSnapshot.data()?['isArchived'] == true) {
          throw StateError('The selected customer is unavailable.');
        }
      }
      final productSnapshots =
          <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final productId in productIds) {
        final productReference = paths.products().doc(productId);
        productSnapshots[productId] = await transaction.get(productReference);
      }

      final batchSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final references in batchReferencesByProduct.values) {
        for (final reference in references) {
          batchSnapshots[reference.id] = await transaction.get(reference);
        }
      }

      final quantitiesByBatch = <String, double>{};
      final remainingByBatch = <String, double>{};
      final pieceIndexesByBatch = <String, Set<int>>{};
      final resolvedItems = <TransactionItem>[];
      for (final item in items) {
        final productSnapshot = productSnapshots[item.productId]!;
        if (!productSnapshot.exists ||
            productSnapshot.data()?['isArchived'] != false) {
          throw StateError('A selected product is no longer available.');
        }
        final productData = productSnapshot.data()!;
        final storedSellUnit = _normalizeSellUnit(
          productData['sellUnit'] as String? ??
              productData['unit'] as String? ??
              'kg',
        );
        if (storedSellUnit != _normalizeSellUnit(item.sellUnit)) {
          throw StateError(
            'The selling unit for ${item.productName} changed. Refresh and try again.',
          );
        }
        final productAverage = (productData['avgKgPerPiece'] as num?)
            ?.toDouble();
        final productPricePerKg =
            (productData['pricePerKgCentavos'] as num?)?.toInt() ??
            (storedSellUnit == 'kg'
                ? (productData['priceCentavos'] as num?)?.toInt()
                : null) ??
            0;

        final batches =
            (batchReferencesByProduct[item.productId] ?? const [])
                .map((reference) => batchSnapshots[reference.id]!)
                .where(
                  (snapshot) =>
                      snapshot.exists &&
                      snapshot.data()?['isArchived'] == false,
                )
                .toList()
              ..sort((a, b) {
                final aData = a.data();
                final bData = b.data();
                return compareFifoLots(
                  aDeliveryDate: _toDateTime(aData?['deliveryDate']),
                  aCreatedAt: _toDateTime(aData?['createdAt']),
                  aCode: _batchCode(aData, a.id),
                  aId: a.id,
                  bDeliveryDate: _toDateTime(bData?['deliveryDate']),
                  bCreatedAt: _toDateTime(bData?['createdAt']),
                  bCode: _batchCode(bData, b.id),
                  bId: b.id,
                );
              });
        void resolveLot(String lotId, double quantity, double weight) {
          final data = batchSnapshots[lotId]!.data()!;
          final storedPrice = (data['pricePerKgCentavos'] as num?)?.toInt();
          if (item.lotId != null &&
              (item.lotId != lotId ||
                  (item.estimatedWeightKg - weight).abs() > 1e-9 ||
                  (storedPrice != null &&
                      storedPrice > 0 &&
                      storedPrice != item.pricePerKgCentavos))) {
            throw StateError(
              'Batch availability or price changed. Review the sale and try again.',
            );
          }
          resolvedItems.add(
            TransactionItem(
              productId: item.productId,
              productName: item.productName,
              sellUnit: item.sellUnit,
              quantity: quantity,
              estimatedWeightKg: weight,
              pricePerKgCentavos: storedPrice != null && storedPrice > 0
                  ? storedPrice
                  : item.pricePerKgCentavos,
              lotId: lotId,
              costBasisPerKgCentavos: (data['costBasisPerKgCentavos'] as num?)
                  ?.toInt(),
              pieceIndexes: item.pieceIndexes,
              pieceWeightsKg: item.pieceWeightsKg,
            ),
          );
        }

        if (_normalizeSellUnit(item.sellUnit) == 'kg') {
          final allocations = allocateFifo(
            quantity: item.quantity,
            lots: batches.map((batch) {
              final data = batch.data()!;
              final remaining =
                  remainingByBatch[batch.id] ??
                  (data['remainingQuantity'] as num?)?.toDouble() ??
                  0;
              return (
                lotId: batch.id,
                remainingKg: remaining,
                pricePerKgCentavos:
                    (data['pricePerKgCentavos'] as num?)?.toInt() ??
                    productPricePerKg,
                costBasisPerKgCentavos:
                    (data['costBasisPerKgCentavos'] as num?)?.toInt() ?? 0,
                deliveryDate: _toDateTime(data['deliveryDate']),
                createdAt: _toDateTime(data['createdAt']),
                batchCode: _batchCode(data, batch.id),
              );
            }).toList(),
          );
          for (final allocation in allocations) {
            resolveLot(
              allocation.lotId,
              allocation.quantity,
              allocation.quantity,
            );
            remainingByBatch.update(
              allocation.lotId,
              (quantity) => quantity - allocation.quantity,
              ifAbsent: () =>
                  ((batchSnapshots[allocation.lotId]!
                                  .data()?['remainingQuantity']
                              as num?)
                          ?.toDouble() ??
                      0) -
                  allocation.quantity,
            );
            quantitiesByBatch.update(
              allocation.lotId,
              (quantity) => quantity + allocation.quantity,
              ifAbsent: () => allocation.quantity,
            );
          }
        } else if (item.pieceIndexes.isNotEmpty) {
          final lotId = item.lotId;
          if (lotId == null || item.pieceWeightsKg.length != item.pieceIndexes.length ||
              item.pieceIndexes.length != item.quantity.toInt()) {
            throw StateError('Choose valid weighed pieces for ${item.productName}.');
          }
          final batchData = batchSnapshots[lotId]?.data();
          if (batchData == null || batchData['productId'] != item.productId) {
            throw StateError('The selected piece batch is no longer available.');
          }
          final rawRemaining = batchData['remainingPieceWeightsKg'];
          final rawOriginal = batchData['pieceWeightsKg'];
          final average = (batchData['avgKgPerPiece'] as num?)?.toDouble() ?? productAverage ?? 0;
          final remainingPieces = (remainingByBatch[lotId] ??
              (batchData['remainingQuantity'] as num?)?.toDouble() ?? 0).floor();
          final availableWeights = rawRemaining is List && rawRemaining.isNotEmpty
              ? rawRemaining.whereType<num>().map((value) => value.toDouble()).toList()
              : rawOriginal is List && rawOriginal.isNotEmpty
                  ? rawOriginal.whereType<num>().map((value) => value.toDouble()).take(remainingPieces).toList()
                  : List<double>.filled(remainingPieces, average);
          final uniqueIndexes = item.pieceIndexes.toSet();
          if (uniqueIndexes.length != item.pieceIndexes.length ||
              item.pieceIndexes.any((index) => index < 0 || index >= availableWeights.length) ||
              item.pieceIndexes.asMap().entries.any((entry) =>
                  (availableWeights[item.pieceIndexes[entry.key]] - item.pieceWeightsKg[entry.key]).abs() > 1e-9)) {
            throw StateError('Piece availability changed. Review the selected pieces.');
          }
          final weight = item.pieceWeightsKg.fold<double>(0, (sum, value) => sum + value);
          resolveLot(lotId, item.quantity, weight);
          pieceIndexesByBatch.putIfAbsent(lotId, () => <int>{}).addAll(item.pieceIndexes);
          remainingByBatch.update(
            lotId,
            (quantity) => quantity - item.quantity,
            ifAbsent: () => remainingPieces - item.quantity,
          );
          quantitiesByBatch.update(
            lotId,
            (quantity) => quantity + item.quantity,
            ifAbsent: () => item.quantity,
          );
        } else {
          final allocations = allocateFifoPieces(
            pieces: item.quantity.toInt(),
            lots: batches.map((batch) {
              final data = batch.data()!;
              final remaining =
                  remainingByBatch[batch.id] ??
                  (data['remainingQuantity'] as num?)?.toDouble() ??
                  0;
              final avgKgPerPiece =
                  (data['avgKgPerPiece'] as num?)?.toDouble() ?? productAverage;
              return (
                lotId: batch.id,
                remainingPieces: remaining.floor(),
                avgKgPerPiece: avgKgPerPiece,
                pricePerKgCentavos:
                    (data['pricePerKgCentavos'] as num?)?.toInt() ??
                    productPricePerKg,
                costBasisPerKgCentavos:
                    (data['costBasisPerKgCentavos'] as num?)?.toInt() ?? 0,
                deliveryDate: _toDateTime(data['deliveryDate']),
                createdAt: _toDateTime(data['createdAt']),
                batchCode: _batchCode(data, batch.id),
              );
            }).toList(),
          );
          for (final allocation in allocations) {
            resolveLot(
              allocation.lotId,
              allocation.pieces.toDouble(),
              allocation.estimatedWeightKg,
            );
            remainingByBatch.update(
              allocation.lotId,
              (quantity) => quantity - allocation.pieces,
              ifAbsent: () =>
                  ((batchSnapshots[allocation.lotId]!
                                  .data()?['remainingQuantity']
                              as num?)
                          ?.toDouble() ??
                      0) -
                  allocation.pieces,
            );
            quantitiesByBatch.update(
              allocation.lotId,
              (quantity) => quantity + allocation.pieces,
              ifAbsent: () => allocation.pieces.toDouble(),
            );
          }
        }
      }

      final total = resolvedItems.fold<int>(
        0,
        (totalCentavos, item) => totalCentavos + item.lineTotalCentavos,
      );
      if (amountPaidCentavos > total) {
        throw ArgumentError('Amount paid cannot exceed the total.');
      }
      final balance = total - amountPaidCentavos;
      if (balance > 0 && paymentDueDate == null) {
        throw ArgumentError(
          'A payment due date is required when a balance remains.',
        );
      }

      final logReferences = <DocumentReference<Map<String, dynamic>>>[
        for (var index = 0; index < quantitiesByBatch.length; index++)
          paths.inventoryLogs().doc(),
      ];
      final now = Timestamp.fromDate(transactionDate);
      transaction.set(transactionReference, {
        'customerId': ?customerId,
        if (customerSnapshot != null)
          'customerName': customerSnapshot.data()?['name'],
        'paymentMethod': paymentMethod,
        'cashReceivedCentavos': ?cashReceivedCentavos,
        'paymentReference': ?paymentReference,
        'paymentPhotoUrl': ?paymentPhotoUrl,
        'totalCentavos': total,
        'amountPaidCentavos': amountPaidCentavos,
        'checkoutPaidCentavos': amountPaidCentavos,
        'balanceCentavos': balance,
        'status': balance == 0 ? 'paid' : 'partial',
        if (balance > 0 && paymentDueDate != null)
          'paymentDueDate': Timestamp.fromDate(paymentDueDate),
        'date': now,
        'createdByUserId': userId,
      });
      if (customerSnapshot != null && balance > 0) {
        transaction.update(customerSnapshot.reference, {
          'outstandingBalance': FieldValue.increment(balance),
        });
      }
      for (var index = 0; index < resolvedItems.length; index++) {
        transaction.set(
          paths.transactionItems().doc(),
          resolvedItems[index].toMap(transactionId: transactionReference.id),
        );
      }

      var logIndex = 0;
      for (final entry in quantitiesByBatch.entries) {
        final batchSnapshot = batchSnapshots[entry.key]!;
        final batchData = batchSnapshot.data()!;
        final remaining =
            (batchData['remainingQuantity'] as num?)?.toDouble() ?? 0;
        transaction.update(batchSnapshot.reference, {
          'remainingQuantity': remaining - entry.value,
          if (pieceIndexesByBatch[entry.key]?.isNotEmpty == true)
            'remainingPieceWeightsKg': _remainingPieceWeightsAfterSale(
              batchData,
              pieceIndexesByBatch[entry.key]!,
            ),
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedByUserId': userId,
        });
        transaction.set(logReferences[logIndex++], {
          'batchId': entry.key,
          'productId': batchData['productId'],
          'type': InventoryLogType.outStock.wireValue,
          'quantity': entry.value,
          'reason': 'POS Sale',
          'referenceId': transactionReference.id,
          'timestamp': now,
          'userId': userId,
        });
      }
      return SaleReceipt(
        transactionId: transactionReference.id,
        items: resolvedItems,
        totalCentavos: total,
        amountPaidCentavos: amountPaidCentavos,
        customerName: customerSnapshot?.data()?['name'] as String?,
        paymentMethod: paymentMethod,
        cashReceivedCentavos: cashReceivedCentavos,
        paymentReference: paymentReference,
        paymentPhotoUrl: paymentPhotoUrl,
        date: transactionDate,
        paymentDueDate: balance > 0 ? paymentDueDate : null,
      );
    });
    return receipt;
  }

  List<double> _remainingPieceWeightsAfterSale(
    Map<String, dynamic> batchData,
    Set<int> soldIndexes,
  ) {
    final rawRemaining = batchData['remainingPieceWeightsKg'];
    final rawOriginal = batchData['pieceWeightsKg'];
    final remainingCount = ((batchData['remainingQuantity'] as num?)?.toDouble() ?? 0).floor();
    final average = (batchData['avgKgPerPiece'] as num?)?.toDouble() ?? 0;
    final weights = rawRemaining is List && rawRemaining.isNotEmpty
        ? rawRemaining.whereType<num>().map((value) => value.toDouble()).toList()
        : rawOriginal is List && rawOriginal.isNotEmpty
            ? rawOriginal.whereType<num>().map((value) => value.toDouble()).take(remainingCount).toList()
            : List<double>.filled(remainingCount, average);
    for (final index in soldIndexes.toList()..sort((a, b) => b.compareTo(a))) {
      if (index >= 0 && index < weights.length) weights.removeAt(index);
    }
    return weights;
  }

  String _normalizeSellUnit(String sellUnit) =>
      sellUnit == 'pcs' ? 'pc' : sellUnit;

  String _batchCode(Map<String, dynamic>? data, String fallbackId) {
    for (final value in [data?['batchId'], data?['referenceId']]) {
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return fallbackId;
  }

  DateTime? _toDateTime(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}
