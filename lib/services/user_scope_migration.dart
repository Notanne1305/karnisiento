import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:karnisiento/services/firestore_paths.dart';

class UserScopeMigration {
  UserScopeMigration(this._paths);

  final FirestorePaths _paths;

  static const collections = [
    'products',
    'customers',
    'suppliers',
    'inventory_batches',
    'inventory_logs',
    'stock_adjustments',
    'slaughter_records',
    'meat_yield_items',
    'transactions',
    'transaction_items',
    'payments',
    'payment_allocations',
    'expenses',
    'marketPrices',
    'settings',
    'counters',
    'migrations',
  ];

  Future<Map<String, int>> migrateToUserScope(
    String ownerUid, {
    bool dryRun = false,
  }) async {
    if (ownerUid.trim().isEmpty) {
      throw ArgumentError.value(ownerUid, 'ownerUid', 'A UID is required.');
    }
    if (ownerUid != _paths.uid) {
      throw StateError(
        'Sign in as the data owner before migrating that account.',
      );
    }

    final counts = <String, int>{};
    for (final name in collections) {
      final snapshot = await _paths.migrationSource(name).get();
      counts[name] = snapshot.docs.length;
      debugPrint(
        'User-scope migration ${dryRun ? 'dry run' : 'copy'}: '
        '$name (${snapshot.docs.length} documents)',
      );
      if (dryRun || snapshot.docs.isEmpty) continue;

      final target = _paths.migrationTarget(name);
      for (var start = 0; start < snapshot.docs.length; start += 500) {
        final end = (start + 500).clamp(0, snapshot.docs.length);
        final batch = _paths.firestore.batch();
        for (final document in snapshot.docs.sublist(start, end)) {
          batch.set(
            target.doc(document.id),
            document.data(),
            SetOptions(merge: true),
          );
        }
        await batch.commit();
      }
    }
    return counts;
  }
}
