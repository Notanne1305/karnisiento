/// Application-wide constants, collection names, and configuration keys.
class AppConstants {
  AppConstants._();

  static const String appName = 'KarniSiento';
  static const String appTagline = 'Pork Inventory, POS & Debt Management';
  static const String currencySymbol = '₱';
  static const String currencyCode = 'PHP';

  // Firestore collection names (aligned with Section 7 of the guide)
  static const String usersCollection = 'users';
  static const String customersCollection = 'customers';
  static const String suppliersCollection = 'suppliers';
  static const String productsCollection = 'products';
  static const String inventoryBatchesCollection = 'inventory_batches';
  static const String stockAdjustmentsCollection = 'stock_adjustments';
  static const String inventoryLogsCollection = 'inventory_logs';
  static const String slaughterRecordsCollection = 'slaughter_records';
  static const String meatYieldItemsCollection = 'meat_yield_items';
  static const String transactionsCollection = 'transactions';
  static const String transactionItemsCollection = 'transaction_items';
  static const String paymentsCollection = 'payments';
  static const String paymentAllocationsCollection = 'payment_allocations';
  static const String expensesCollection = 'expenses';
}
