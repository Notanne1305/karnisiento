import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FirestorePaths {
  FirestorePaths({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      uid = _requireUid(auth ?? FirebaseAuth.instance);

  final FirebaseFirestore _firestore;
  final String uid;

  FirebaseFirestore get firestore => _firestore;

  static String _requireUid(FirebaseAuth auth) {
    final uid = auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('Firestore access requires a signed-in user.');
    }
    return uid;
  }

  DocumentReference<Map<String, dynamic>> profile() =>
      _firestore.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _collection(String name) =>
      profile().collection(name);

  DocumentReference<Map<String, dynamic>> product(String id) =>
      products().doc(id);
  DocumentReference<Map<String, dynamic>> customer(String id) =>
      customers().doc(id);
  DocumentReference<Map<String, dynamic>> supplier(String id) =>
      suppliers().doc(id);
  DocumentReference<Map<String, dynamic>> lot(String id) => lots().doc(id);
  DocumentReference<Map<String, dynamic>> batch(String id) => batches().doc(id);
  DocumentReference<Map<String, dynamic>> inventoryLog(String id) =>
      inventoryLogs().doc(id);
  DocumentReference<Map<String, dynamic>> stockAdjustment(String id) =>
      stockAdjustments().doc(id);
  DocumentReference<Map<String, dynamic>> slaughterRecord(String id) =>
      slaughterRecords().doc(id);
  DocumentReference<Map<String, dynamic>> transaction(String id) =>
      transactions().doc(id);
  DocumentReference<Map<String, dynamic>> transactionItem(String id) =>
      transactionItems().doc(id);
  DocumentReference<Map<String, dynamic>> payment(String id) =>
      payments().doc(id);
  DocumentReference<Map<String, dynamic>> paymentAllocation(String id) =>
      paymentAllocations().doc(id);
  DocumentReference<Map<String, dynamic>> expense(String id) =>
      expenses().doc(id);
  DocumentReference<Map<String, dynamic>> marketPrice(String id) =>
      marketPrices().doc(id);
  DocumentReference<Map<String, dynamic>> setting(String id) =>
      settings().doc(id);
  DocumentReference<Map<String, dynamic>> counter(String id) =>
      counters().doc(id);

  CollectionReference<Map<String, dynamic>> products() =>
      _collection('products');
  CollectionReference<Map<String, dynamic>> customers() =>
      _collection('customers');
  CollectionReference<Map<String, dynamic>> customerMobileNumbers() =>
      _collection('customer_mobile_numbers');
  CollectionReference<Map<String, dynamic>> suppliers() =>
      _collection('suppliers');
  CollectionReference<Map<String, dynamic>> lots() =>
      _collection('inventory_batches');
  CollectionReference<Map<String, dynamic>> batches() => lots();
  CollectionReference<Map<String, dynamic>> inventoryLogs() =>
      _collection('inventory_logs');
  CollectionReference<Map<String, dynamic>> stockAdjustments() =>
      _collection('stock_adjustments');
  CollectionReference<Map<String, dynamic>> slaughterRecords() =>
      _collection('slaughter_records');
  CollectionReference<Map<String, dynamic>> meatYieldItems() =>
      _collection('meat_yield_items');
  CollectionReference<Map<String, dynamic>> transactions() =>
      _collection('transactions');
  CollectionReference<Map<String, dynamic>> transactionItems() =>
      _collection('transaction_items');
  CollectionReference<Map<String, dynamic>> payments() =>
      _collection('payments');
  CollectionReference<Map<String, dynamic>> paymentAllocations() =>
      _collection('payment_allocations');
  CollectionReference<Map<String, dynamic>> expenses() =>
      _collection('expenses');
  CollectionReference<Map<String, dynamic>> marketPrices() =>
      _collection('marketPrices');
  CollectionReference<Map<String, dynamic>> settings() =>
      _collection('settings');
  CollectionReference<Map<String, dynamic>> counters() =>
      _collection('counters');
  CollectionReference<Map<String, dynamic>> migrations() =>
      _collection('migrations');

  CollectionReference<Map<String, dynamic>> migrationTarget(String name) {
    switch (name) {
      case 'products':
        return products();
      case 'customers':
        return customers();
      case 'suppliers':
        return suppliers();
      case 'inventory_batches':
        return lots();
      case 'inventory_logs':
        return inventoryLogs();
      case 'stock_adjustments':
        return stockAdjustments();
      case 'slaughter_records':
        return slaughterRecords();
      case 'meat_yield_items':
        return meatYieldItems();
      case 'transactions':
        return transactions();
      case 'transaction_items':
        return transactionItems();
      case 'payments':
        return payments();
      case 'payment_allocations':
        return paymentAllocations();
      case 'expenses':
        return expenses();
      case 'marketPrices':
        return marketPrices();
      case 'settings':
        return settings();
      case 'counters':
        return counters();
      case 'migrations':
        return migrations();
      default:
        throw ArgumentError.value(
          name,
          'name',
          'Unsupported legacy collection.',
        );
    }
  }

  CollectionReference<Map<String, dynamic>> migrationSource(String name) =>
      _firestore.collection(name);
}
