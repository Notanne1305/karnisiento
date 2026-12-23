import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/inventory_log.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/models/stock_adjustment.dart';
import 'package:karnisiento/models/supplier.dart';
import 'package:karnisiento/services/firestore_paths.dart';
import 'package:karnisiento/utils/default_parts.dart';
import 'package:intl/intl.dart';

class StockReceiptEntry {
  const StockReceiptEntry({
    required this.productId,
    required this.quantity,
    required this.costCentavos,
    this.unit = 'kg',
    this.supplierId,
    this.deliveryDate,
    this.pricePerKgCentavos,
    this.costBasisPerKgCentavos,
    this.avgKgPerPiece,
    this.pieceWeightsKg = const [],
  });

  final String productId;
  final double quantity;
  final int costCentavos;
  final String unit;
  final String? supplierId;
  final DateTime? deliveryDate;
  final int? pricePerKgCentavos;
  final int? costBasisPerKgCentavos;
  final double? avgKgPerPiece;
  final List<double> pieceWeightsKg;
}

class InventoryService {
  InventoryService({required this.paths});

  final FirestorePaths paths;
  FirebaseFirestore get _firestore => paths.firestore;

  String get _userId => paths.uid;

  CollectionReference<Map<String, dynamic>> get _products => paths.products();
  CollectionReference<Map<String, dynamic>> get _suppliers => paths.suppliers();
  CollectionReference<Map<String, dynamic>> get _batches => paths.batches();
  CollectionReference<Map<String, dynamic>> get _logs => paths.inventoryLogs();
  CollectionReference<Map<String, dynamic>> get _slaughterRecords =>
      paths.slaughterRecords();

  Stream<List<Product>> watchActiveProducts() => _products.snapshots().map(
    (snapshot) => snapshot.docs
        .map((doc) => Product.fromMap({...doc.data(), 'id': doc.id}))
        .where((product) => !product.isArchived)
        .toList(),
  );

  Future<void> ensureDefaultParts() async {
    final snapshot = await _products.get();
    final names = snapshot.docs
        .map(
          (doc) => (doc.data()['name'] as String? ?? '').trim().toLowerCase(),
        )
        .toSet();
    for (final part in DefaultParts.all) {
      if (names.contains(part.name.toLowerCase())) continue;
      await createProduct(
        name: part.name,
        pricePerKgCentavos: 0,
        costCentavos: 0,
        sellUnit: 'kg',
      );
    }
  }

  Stream<List<Product>> watchArchivedProducts() => _products
      .where('isArchived', isEqualTo: true)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs
                .map((doc) => Product.fromMap({...doc.data(), 'id': doc.id}))
                .toList()
              ..sort(
                (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
              ),
      );

  Stream<List<Supplier>> watchSuppliers() =>
      _suppliers.snapshots().map((snapshot) {
        final suppliers =
            snapshot.docs
                .map((doc) => Supplier.fromMap({...doc.data(), 'id': doc.id}))
                .where((supplier) => !supplier.isArchived)
                .toList()
              ..sort(
                (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
              );
        return suppliers;
      });

  Stream<List<Supplier>> watchArchivedSuppliers() => _suppliers
      .where('isArchived', isEqualTo: true)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs
                .map((doc) => Supplier.fromMap({...doc.data(), 'id': doc.id}))
                .toList()
              ..sort(
                (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
              ),
      );

  Future<void> restoreSupplier(String id) =>
      _setArchived(_suppliers, id, false, 'supplier');

  Future<void> archiveSupplier(String id) =>
      _setArchived(_suppliers, id, true, 'supplier');

  Future<void> updateSupplier({
    required String id,
    required String name,
    String? contactInfo,
    String? address,
    String? notes,
    String? photoUrl,
    bool removePhoto = false,
  }) async {
    if (name.trim().isEmpty) {
      throw ArgumentError('A supplier name is required.');
    }
    final reference = _suppliers.doc(id);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      if (!snapshot.exists) throw StateError('The supplier no longer exists.');
      transaction.update(reference, {
        'name': name.trim(),
        'contactInfo': contactInfo == null || contactInfo.trim().isEmpty
            ? FieldValue.delete()
            : contactInfo.trim(),
        'address': address == null || address.trim().isEmpty
            ? FieldValue.delete()
            : address.trim(),
        'notes': notes == null || notes.trim().isEmpty
            ? FieldValue.delete()
            : notes.trim(),
        if (removePhoto) 'photoUrl': FieldValue.delete(),
        if (!removePhoto && photoUrl != null) 'photoUrl': photoUrl,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedByUserId': _userId,
      });
    });
  }

  Stream<List<InventoryBatch>> watchSupplierLots(String id) => _batches
      .where('supplierId', isEqualTo: id)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs
                .map(
                  (doc) =>
                      InventoryBatch.fromMap({...doc.data(), 'id': doc.id}),
                )
                .toList()
              ..sort(
                (a, b) => (b.deliveryDate ?? b.createdAt ?? DateTime(0))
                    .compareTo(a.deliveryDate ?? a.createdAt ?? DateTime(0)),
              ),
      );

  Future<void> deleteSupplier(String id) async {
    final references = await Future.wait([
      _batches.where('supplierId', isEqualTo: id).limit(1).get(),
      _slaughterRecords.where('supplierId', isEqualTo: id).limit(1).get(),
    ]);
    if (references.any((snapshot) => snapshot.docs.isNotEmpty)) {
      throw StateError(
        'This supplier has inventory or live pig records. Archive it instead.',
      );
    }
    await _suppliers.doc(id).delete();
  }

  Future<String> createSupplier({
    required String name,
    String? contactInfo,
    String? address,
    String? notes,
    String? photoUrl,
  }) async {
    if (name.trim().isEmpty) {
      throw ArgumentError('A supplier name is required.');
    }
    final userId = _userId;
    final now = Timestamp.now();
    final reference = _suppliers.doc();
    await reference.set({
      'name': name.trim(),
      if (contactInfo != null && contactInfo.trim().isNotEmpty)
        'contactInfo': contactInfo.trim(),
      if (address != null && address.trim().isNotEmpty) 'address': address.trim(),
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      if (photoUrl != null && photoUrl.trim().isNotEmpty) 'photoUrl': photoUrl.trim(),
      'isArchived': false,
      'createdAt': now,
      'updatedAt': now,
      'updatedByUserId': userId,
    });
    return reference.id;
  }

  Stream<List<InventoryBatch>> watchActiveBatches() => _batches.snapshots().map(
    (snapshot) => snapshot.docs
        .map((doc) => InventoryBatch.fromMap({...doc.data(), 'id': doc.id}))
        .where((lot) => !lot.isArchived)
        .toList(),
  );

  Stream<({List<InventoryBatch> lots, bool isFromCache})> watchStockLots() =>
      _batches
          .where('remainingQuantity', isGreaterThan: 0)
          .snapshots(includeMetadataChanges: true)
          .map(
            (snapshot) => (
              lots: snapshot.docs
                  .map(
                    (doc) =>
                        InventoryBatch.fromMap({...doc.data(), 'id': doc.id}),
                  )
                  .where((lot) => !lot.isArchived)
                  .toList(),
              isFromCache: snapshot.metadata.isFromCache,
            ),
          );

  Stream<List<InventoryBatch>> watchUsedProductLots(
    String productId,
  ) => _batches
      .where('productId', isEqualTo: productId)
      .where('remainingQuantity', isEqualTo: 0)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs
                .map(
                  (doc) =>
                      InventoryBatch.fromMap({...doc.data(), 'id': doc.id}),
                )
                .where((lot) => !lot.isArchived && lot.remainingQuantity <= 0)
                .toList()
              ..sort(
                (a, b) => (b.createdAt ?? b.deliveryDate ?? DateTime(0))
                    .compareTo(a.createdAt ?? a.deliveryDate ?? DateTime(0)),
              ),
      );

  Future<void> updateLowStockThreshold(
    String productId,
    double quantity,
  ) async {
    if (!quantity.isFinite || quantity < 0) {
      throw ArgumentError('Enter a valid non-negative stock threshold.');
    }
    await _products.doc(productId).update({
      'lowStockKg': quantity,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedByUserId': _userId,
    });
  }

  Stream<List<InventoryBatch>> watchArchivedBatches() => _batches
      .where('isArchived', isEqualTo: true)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs
                .map(
                  (doc) =>
                      InventoryBatch.fromMap({...doc.data(), 'id': doc.id}),
                )
                .toList()
              ..sort((a, b) {
                final aDate = a.deliveryDate ?? a.createdAt ?? DateTime(0);
                final bDate = b.deliveryDate ?? b.createdAt ?? DateTime(0);
                return bDate.compareTo(aDate);
              }),
      );

  Stream<List<InventoryBatch>> watchBatchGroup(String code) =>
      _batches.snapshots().map(
        (snapshot) => snapshot.docs
            .map((doc) => InventoryBatch.fromMap({...doc.data(), 'id': doc.id}))
            .where(
              (batch) =>
                  (batch.batchId ?? batch.referenceId ?? batch.id) == code,
            )
            .toList(),
      );

  Stream<List<LivePigRegistration>> watchLivePigRegistrations() =>
      _slaughterRecords
          .where('registrationType', isEqualTo: 'live_pig')
          .snapshots()
          .map((snapshot) {
            final registrations = snapshot.docs
                .map(
                  (doc) => LivePigRegistration.fromMap({
                    ...doc.data(),
                    'id': doc.id,
                  }),
                )
                .toList();
            registrations.sort((a, b) {
              final aPending = a.status == 'pending';
              final bPending = b.status == 'pending';
              if (aPending != bPending) return aPending ? -1 : 1;
              return b.purchaseDate.compareTo(a.purchaseDate);
            });
            return registrations;
          });

  Stream<String?> watchLivePigBatchPhoto(String batchCode) {
    final normalizedBatchCode = batchCode.trim();
    if (normalizedBatchCode.isEmpty) return Stream.value(null);
    return _slaughterRecords
        .where('batchCode', isEqualTo: normalizedBatchCode)
        .limit(1)
        .snapshots()
        .map((snapshot) {
          if (snapshot.docs.isEmpty) return null;
          final data = snapshot.docs.first.data();
          for (final value in [data['photoUrl'], data['documentationUrl']]) {
            if (value is String && value.trim().isNotEmpty) return value.trim();
          }
          return null;
        });
  }

  Stream<List<LivePigRegistration>> watchPendingLivePigRegistrations() =>
      watchLivePigRegistrations().map(
        (registrations) => registrations
            .where((registration) => registration.status == 'pending')
            .toList(),
      );

  String newLivePigRegistrationId() => _slaughterRecords.doc().id;

  static String fallbackLivePigBatchCode(DateTime date) {
    const characters = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    final random = Random.secure();
    final suffix = List.generate(
      3,
      (_) => characters[random.nextInt(characters.length)],
    ).join();
    return 'LP-${DateFormat('yyyyMMdd').format(date)}-$suffix';
  }

  Future<String> nextLivePigBatchCode(
    DateTime date, {
    required String fallbackCode,
  }) async {
    final dateKey = DateFormat('yyyyMMdd').format(date);
    final counter = paths.counters().doc('livePig_$dateKey');
    try {
      final sequence = await _firestore
          .runTransaction<int>((transaction) async {
            final snapshot = await transaction.get(counter);
            final next =
                ((snapshot.data()?['lastSequence'] as num?)?.toInt() ?? 0) + 1;
            transaction.set(counter, {
              'lastSequence': next,
              'updatedAt': FieldValue.serverTimestamp(),
            });
            return next;
          })
          .timeout(const Duration(seconds: 3));
      if (sequence > 999) return fallbackCode;
      return 'LP-$dateKey-${sequence.toString().padLeft(3, '0')}';
    } catch (error) {
      return fallbackCode;
    }
  }

  static String fallbackAlreadyButcheredBatchCode(DateTime date) {
    const characters = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    final random = Random.secure();
    final suffix = List.generate(
      3,
      (_) => characters[random.nextInt(characters.length)],
    ).join();
    return 'AB-${DateFormat('yyyyMMdd').format(date)}-$suffix';
  }

  Future<String> nextAlreadyButcheredBatchCode(
    DateTime date, {
    required String fallbackCode,
  }) async {
    final dateKey = DateFormat('yyyyMMdd').format(date);
    final counter = paths.counters().doc('alreadyButchered_$dateKey');
    try {
      final sequence = await _firestore
          .runTransaction<int>((transaction) async {
            final snapshot = await transaction.get(counter);
            final next =
                ((snapshot.data()?['lastSequence'] as num?)?.toInt() ?? 0) + 1;
            transaction.set(counter, {
              'lastSequence': next,
              'updatedAt': FieldValue.serverTimestamp(),
            });
            return next;
          })
          .timeout(const Duration(seconds: 3));
      if (sequence > 999) return fallbackCode;
      return 'AB-$dateKey-${sequence.toString().padLeft(3, '0')}';
    } catch (error) {
      return fallbackCode;
    }
  }

  Future<void> saveLivePigRegistrationDraft({
    required String id,
    required String batchCode,
    required int currentStep,
    required DateTime purchaseDate,
    required String supplierId,
    required String liveWeightInput,
    required int purchaseCostCentavos,
    required Map<String, String> draftFields,
    String? photoUrl,
    String? photoPublicId,
    bool isNew = false,
  }) async {
    final userId = _userId;
    final reference = _slaughterRecords.doc(id);
    final liveWeight = double.tryParse(liveWeightInput.trim());
    await reference.set({
      'registrationType': 'live_pig',
      'batchCode': batchCode,
      'purchaseDate': Timestamp.fromDate(purchaseDate),
      'liveWeightKg': liveWeight != null && liveWeight.isFinite
          ? liveWeight
          : 0,
      'purchaseCostCentavos': purchaseCostCentavos,
      'supplierId': supplierId,
      'status': 'pending',
      'currentStep': currentStep,
      'draftFields': draftFields,
      'documentationUrl': photoUrl,
      'photoUrl': photoUrl,
      'photoPublicId': photoPublicId,
      if (isNew) 'createdAt': Timestamp.now(),
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedByUserId': userId,
    }, SetOptions(merge: true));
  }

  Future<void> deleteLivePigRegistrationDraft(String id) =>
      _slaughterRecords.doc(id).delete();

  Future<void> restoreLivePigRegistrationDraft(
    String id,
    Map<String, dynamic> data,
  ) => _slaughterRecords.doc(id).set(data);

  Future<void> completeLivePigRegistration(String id) async {
    await _slaughterRecords.doc(id).update({
      'status': 'completed',
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedByUserId': _userId,
    });
  }

  Stream<List<InventoryLog>> watchInventoryLogs({
    String? productId,
    String? batchId,
  }) {
    Query<Map<String, dynamic>> query = _logs;
    if (productId != null) {
      query = query.where('productId', isEqualTo: productId);
    }
    if (batchId != null) {
      query = query.where('batchId', isEqualTo: batchId);
    }
    return query.snapshots().map((snapshot) {
      final logs =
          snapshot.docs
              .map((doc) => InventoryLog.fromMap({...doc.data(), 'id': doc.id}))
              .toList()
            ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return logs;
    });
  }

  Future<String> createProduct({
    required String name,
    required int pricePerKgCentavos,
    required int costCentavos,
    required String sellUnit,
    double? avgKgPerPiece,
    double? lowStockKg,
    String? photoUrl,
    String? photoPublicId,
  }) async {
    final threshold = lowStockKg ?? (sellUnit == 'kg' ? 5.0 : 2.0);
    if (name.trim().isEmpty ||
        !{'kg', 'pc', 'pcs'}.contains(sellUnit.trim()) ||
        pricePerKgCentavos < 0 ||
        costCentavos < 0 ||
        !threshold.isFinite ||
        threshold < 0 ||
        (avgKgPerPiece != null &&
            (!avgKgPerPiece.isFinite || avgKgPerPiece <= 0))) {
      throw ArgumentError(
        'Provide a product name, selling unit, valid per-kilogram selling price, and valid cost.',
      );
    }
    final userId = _userId;
    final normalizedName = name.trim().toLowerCase();
    final existingProducts = await _products.get();
    final duplicateExists = existingProducts.docs.any((doc) {
      final existingName = doc.data()['name'];
      return existingName is String &&
          existingName.trim().toLowerCase() == normalizedName;
    });
    if (duplicateExists) {
      throw StateError(
        'A product with this name already exists. Please select it from the dropdown.',
      );
    }

    final now = Timestamp.now();
    final reference = _products.doc();
    await reference.set({
      'name': name.trim(),
      'pricePerKgCentavos': pricePerKgCentavos,
      'costCentavos': costCentavos,
      'sellUnit': sellUnit.trim() == 'pcs' ? 'pc' : sellUnit.trim(),
      'avgKgPerPiece': ?avgKgPerPiece,
      'lowStockKg': threshold,
      if (photoUrl != null && photoUrl.isNotEmpty) 'photoUrl': photoUrl,
      if (photoPublicId != null && photoPublicId.isNotEmpty)
        'photoPublicId': photoPublicId,
      'isArchived': false,
      'createdAt': now,
      'updatedAt': now,
      'updatedByUserId': userId,
    });
    return reference.id;
  }

  Future<void> updateProductPrice({
    required String productId,
    required int pricePerKgCentavos,
  }) => updateProductPrices({productId: pricePerKgCentavos});

  Future<void> updateProduct({
    required String productId,
    required String name,
    required int pricePerKgCentavos,
    required double lowStockKg,
    String? sellUnit,
    double? avgKgPerPiece,
    String? photoUrl,
    String? photoPublicId,
    bool removePhoto = false,
  }) async {
    final normalizedUnit = sellUnit == 'pcs' ? 'pc' : (sellUnit ?? 'kg');
    if (name.trim().isEmpty ||
        !const {'kg', 'pc'}.contains(normalizedUnit) ||
        pricePerKgCentavos < 0 ||
        !lowStockKg.isFinite ||
        lowStockKg < 0 ||
        (avgKgPerPiece != null &&
            (!avgKgPerPiece.isFinite || avgKgPerPiece <= 0))) {
      throw ArgumentError('Enter a valid name, price, and stock threshold.');
    }
    final productReference = _products.doc(productId);
    final currentSnapshot = await productReference.get();
    if (!currentSnapshot.exists) throw StateError('The product no longer exists.');
    final currentData = currentSnapshot.data()!;
    final products = await _products.get();
    if (products.docs.any(
      (doc) =>
          doc.id != productId &&
          (doc.data()['name'] as String? ?? '').trim().toLowerCase() ==
              name.trim().toLowerCase(),
    )) {
      throw StateError('A product with this name already exists.');
    }
    final oldUnit = (currentData['sellUnit'] as String? ?? 'kg') == 'pcs'
        ? 'pc'
        : (currentData['sellUnit'] as String? ?? 'kg');
    var thresholdToSave = lowStockKg;
    if (oldUnit == 'pc' && normalizedUnit == 'kg') {
      final lots = await _batches.where('productId', isEqualTo: productId).get();
      final updates = <(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>)>[];
      var totalPieces = 0.0;
      var totalKilograms = 0.0;
      for (final lot in lots.docs) {
        final data = lot.data();
        final quantity = (data['quantity'] as num?)?.toDouble() ?? 0;
        final remaining = (data['remainingQuantity'] as num?)?.toDouble() ?? quantity;
        final rawWeights = data['pieceWeightsKg'];
        final pieceWeights = rawWeights is List
            ? rawWeights.whereType<num>().map((value) => value.toDouble()).toList()
            : <double>[];
        final recordedAverage = (data['avgKgPerPiece'] as num?)?.toDouble()
            ?? (currentData['avgKgPerPiece'] as num?)?.toDouble();
        final totalWeight = quantity <= 0
            ? 0.0
            : pieceWeights.length == quantity.toInt()
                ? pieceWeights.fold<double>(0, (sum, value) => sum + value)
                : quantity * (recordedAverage ?? 0);
        if (quantity > 0 && (!totalWeight.isFinite || totalWeight <= 0)) {
          throw StateError(
            'Cannot switch to kg because a stock batch for this product has no recorded piece weights.',
          );
        }
        totalPieces += quantity;
        totalKilograms += totalWeight;
        final average = quantity > 0 ? totalWeight / quantity : 0.0;
        final costCentavos = (data['costCentavos'] as num?)?.toInt() ?? 0;
        final existingCostBasis = (data['costBasisPerKgCentavos'] as num?)?.toInt();
        updates.add((lot.reference, {
          'unit': 'kg',
          'quantity': totalWeight,
          'remainingQuantity': remaining * average,
          if (existingCostBasis == null && totalWeight > 0)
            'costBasisPerKgCentavos': (costCentavos / totalWeight).round(),
          'avgKgPerPiece': FieldValue.delete(),
          'pieceWeightsKg': FieldValue.delete(),
          'remainingPieceWeightsKg': FieldValue.delete(),
        }));
      }
      final oldThreshold = (currentData['lowStockKg'] as num?)?.toDouble();
      if (oldThreshold != null && lowStockKg == oldThreshold) {
        final averageKgPerPiece = totalPieces > 0
            ? totalKilograms / totalPieces
            : (currentData['avgKgPerPiece'] as num?)?.toDouble() ?? 0;
        if (averageKgPerPiece > 0) thresholdToSave = lowStockKg * averageKgPerPiece;
      }
      for (var start = 0; start < updates.length; start += 400) {
        final batch = _firestore.batch();
        for (final update in updates.skip(start).take(400)) {
          batch.update(update.$1, update.$2);
        }
        await batch.commit();
      }
    }

    await productReference.update({
      'name': name.trim(),
      'pricePerKgCentavos': pricePerKgCentavos,
      'lowStockKg': thresholdToSave,
      'sellUnit': normalizedUnit,
      'avgKgPerPiece': normalizedUnit == 'pc' ? avgKgPerPiece : FieldValue.delete(),
      if (removePhoto) ...{
        'photoUrl': FieldValue.delete(),
        'photoPublicId': FieldValue.delete(),
      } else if (photoUrl != null) ...{
        'photoUrl': photoUrl,
        'photoPublicId': photoPublicId ?? FieldValue.delete(),
      },
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedByUserId': _userId,
    });
  }

  Future<void> updateProductPrices(Map<String, int> pricesCentavos) async {
    if (pricesCentavos.values.any((price) => price < 0)) {
      throw ArgumentError('Product prices must be non-negative.');
    }
    if (pricesCentavos.isEmpty) return;

    final userId = _userId;
    final batch = _firestore.batch();
    for (final entry in pricesCentavos.entries) {
      batch.update(_products.doc(entry.key), {
        'pricePerKgCentavos': entry.value,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedByUserId': userId,
      });
    }
    await batch.commit();
  }

  Future<void> archiveProduct(String productId) =>
      _setArchived(_products, productId, true, 'product');

  Future<void> restoreProduct(String productId) =>
      _setArchived(_products, productId, false, 'product');

  Future<void> archiveBatch(String batchId) =>
      _setArchived(_batches, batchId, true, 'batch');

  Future<void> restoreBatch(String batchId) =>
      _setArchived(_batches, batchId, false, 'batch');

  Future<void> archiveBatchGroup(String batchCode) async {
    final references = await _batchGroupReferences(batchCode);
    if (references.length > 500) {
      throw StateError('This batch contains too many products to archive.');
    }

    final userId = _userId;
    await _firestore.runTransaction((transaction) async {
      for (final reference in references) {
        final snapshot = await transaction.get(reference);
        if (!snapshot.exists) throw StateError('The batch no longer exists.');
      }
      for (var index = 0; index < references.length; index++) {
        transaction.update(references[index], {
          'isArchived': true,
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedByUserId': userId,
        });
      }
    });
  }

  Future<void> restoreBatchGroup(String batchCode) async {
    final references = await _batchGroupReferences(batchCode);
    if (references.length > 500) {
      throw StateError('This batch contains too many products to restore.');
    }
    await _firestore.runTransaction((transaction) async {
      final snapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final reference in references) {
        final snapshot = await transaction.get(reference);
        if (!snapshot.exists) throw StateError('The batch no longer exists.');
        snapshots.add(snapshot);
      }
      for (final snapshot in snapshots) {
        if (snapshot.data()?['isArchived'] == true) {
          transaction.update(snapshot.reference, {
            'isArchived': false,
            'updatedAt': FieldValue.serverTimestamp(),
            'updatedByUserId': _userId,
          });
        }
      }
    });
  }

  Future<void> deleteArchivedBatchGroup(String batchCode) async {
    final references = await _batchGroupReferences(batchCode);
    for (final reference in references) {
      final snapshot = await reference.get();
      if (snapshot.data()?['isArchived'] != true) {
        throw StateError(
          'This batch still has active products. Archive them first or delete archived entries individually.',
        );
      }
    }
    await deleteBatchGroup(batchCode, requireArchived: true);
  }

  Future<void> deleteBatchGroup(
    String batchCode, {
    bool requireArchived = false,
  }) async {
    final references = await _batchGroupReferences(batchCode);
    final transactionItems = paths.transactionItems();
    final logs = <DocumentReference<Map<String, dynamic>>>[];
    final adjustments = <DocumentReference<Map<String, dynamic>>>[];

    for (final reference in references) {
      final relatedSales = await transactionItems
          .where('lotId', isEqualTo: reference.id)
          .limit(1)
          .get();
      if (relatedSales.docs.isNotEmpty) {
        throw StateError(
          'This batch has sales history and cannot be permanently deleted. Archive it instead.',
        );
      }
      final batchLogs = await _logs
          .where('batchId', isEqualTo: reference.id)
          .get();
      final batchAdjustments = await paths
          .stockAdjustments()
          .where('batchId', isEqualTo: reference.id)
          .get();
      logs.addAll(batchLogs.docs.map((document) => document.reference));
      adjustments.addAll(
        batchAdjustments.docs.map((document) => document.reference),
      );
    }
    if (references.length + logs.length + adjustments.length > 500) {
      throw StateError(
        'This batch has too much history to permanently delete. Archive it instead.',
      );
    }

    await _firestore.runTransaction((transaction) async {
      for (final reference in references) {
        final snapshot = await transaction.get(reference);
        if (!snapshot.exists) throw StateError('The batch no longer exists.');
        final data = snapshot.data()!;
        if (requireArchived && data['isArchived'] != true) {
          throw StateError(
            'This batch still has active products. Archive them first.',
          );
        }
        final quantity = (data['quantity'] as num?)?.toDouble();
        final remainingQuantity = (data['remainingQuantity'] as num?)
            ?.toDouble();
        if (quantity == null || remainingQuantity != quantity) {
          throw StateError(
            'This batch has stock history and cannot be permanently deleted. Archive it instead.',
          );
        }
      }
      for (final reference in logs) {
        transaction.delete(reference);
      }
      for (final reference in adjustments) {
        transaction.delete(reference);
      }
      for (final reference in references) {
        transaction.delete(reference);
      }
    });
  }

  Future<List<DocumentReference<Map<String, dynamic>>>> _batchGroupReferences(
    String batchCode,
  ) async {
    if (batchCode.trim().isEmpty) {
      throw ArgumentError('A batch code is required.');
    }
    final snapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
    for (final field in ['batchId', 'referenceId']) {
      final result = await _batches.where(field, isEqualTo: batchCode).get();
      for (final snapshot in result.docs) {
        final data = snapshot.data();
        if ((data['batchId'] ?? data['referenceId'] ?? snapshot.id) ==
            batchCode) {
          snapshots[snapshot.id] = snapshot;
        }
      }
    }

    final directSnapshot = await _batches.doc(batchCode).get();
    if (directSnapshot.exists &&
        (directSnapshot.data()?['batchId'] ??
                directSnapshot.data()?['referenceId'] ??
                directSnapshot.id) ==
            batchCode) {
      snapshots[directSnapshot.id] = directSnapshot;
    }

    if (snapshots.isEmpty) {
      throw StateError('The batch no longer exists.');
    }
    return snapshots.values.map((snapshot) => snapshot.reference).toList();
  }

  Future<void> _setArchived(
    CollectionReference<Map<String, dynamic>> collection,
    String recordId,
    bool isArchived,
    String recordType,
  ) async {
    final userId = _userId;
    final reference = collection.doc(recordId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      if (!snapshot.exists) {
        throw StateError('The $recordType no longer exists.');
      }
      transaction.update(reference, {
        'isArchived': isArchived,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedByUserId': userId,
      });
    });
  }

  Future<void> deleteBatch(String batchId) async {
    final reference = _batches.doc(batchId);
    final transactionItems = paths.transactionItems();
    final relatedSales = await transactionItems
        .where('lotId', isEqualTo: batchId)
        .limit(1)
        .get();
    if (relatedSales.docs.isNotEmpty) {
      throw StateError(
        'This batch is referenced by sales and cannot be permanently deleted. Keep it archived instead.',
      );
    }

    final logs = await _logs.where('batchId', isEqualTo: batchId).get();
    final adjustments = await paths
        .stockAdjustments()
        .where('batchId', isEqualTo: batchId)
        .get();
    if (logs.docs.length + adjustments.docs.length >= 500) {
      throw StateError(
        'This batch has too much history to permanently delete. Keep it archived instead.',
      );
    }

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      if (!snapshot.exists) {
        throw StateError('The batch no longer exists.');
      }
      final data = snapshot.data()!;
      final quantity = (data['quantity'] as num?)?.toDouble();
      final remainingQuantity = (data['remainingQuantity'] as num?)?.toDouble();
      if (quantity == null || remainingQuantity != quantity) {
        throw StateError(
          'This batch has stock history and cannot be permanently deleted. Keep it archived instead.',
        );
      }
      for (final log in logs.docs) {
        transaction.delete(log.reference);
      }
      for (final adjustment in adjustments.docs) {
        transaction.delete(adjustment.reference);
      }
      transaction.delete(reference);
    });
  }

  Future<void> deleteProduct(String productId) async {
    final relatedBatches = await _batches
        .where('productId', isEqualTo: productId)
        .limit(1)
        .get();
    if (relatedBatches.docs.isNotEmpty) {
      throw StateError(
        'Restore this product and permanently delete its batches before deleting the product.',
      );
    }

    final relatedSales = await paths
        .transactionItems()
        .where('productId', isEqualTo: productId)
        .limit(1)
        .get();
    if (relatedSales.docs.isNotEmpty) {
      throw StateError(
        'This product is referenced by sales and cannot be permanently deleted. Keep it archived instead.',
      );
    }

    final reference = _products.doc(productId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      if (!snapshot.exists) {
        throw StateError('The product no longer exists.');
      }
      transaction.delete(reference);
    });
  }

  Future<String> receiveStock({
    required String productId,
    required double quantity,
    required String source,
    required int costCentavos,
    required String reason,
    String? supplierId,
    DateTime? deliveryDate,
    String? referenceId,
    String unit = 'kg',
    double? avgKgPerPiece,
    int? sellingPricePerKgCentavos,
    int? costBasisPerKgCentavos,
    String? photoUrl,
    String? photoPublicId,
  }) async {
    final ids = await receiveStockEntries(
      entries: [
        StockReceiptEntry(
          productId: productId,
          quantity: quantity,
          costCentavos: costCentavos,
          unit: unit,
          avgKgPerPiece: avgKgPerPiece,
          supplierId: supplierId,
          deliveryDate: deliveryDate,
          pricePerKgCentavos: sellingPricePerKgCentavos,
          costBasisPerKgCentavos: costBasisPerKgCentavos ?? costCentavos,
        ),
      ],
      source: source,
      reason: reason,
      referenceId: referenceId,
      photoUrl: photoUrl,
      photoPublicId: photoPublicId,
    );
    return ids.single;
  }

  Future<List<String>> receiveStockEntries({
    required List<StockReceiptEntry> entries,
    required String source,
    required String reason,
    String? referenceId,
    String? completeRegistrationId,
    Map<String, dynamic>? completionFields,
    String? stockBatchId,
    String? photoUrl,
    String? photoPublicId,
  }) async {
    if (entries.isEmpty ||
        entries.any(
          (entry) =>
              !entry.quantity.isFinite ||
              entry.quantity <= 0 ||
              entry.costCentavos < 0 ||
              !{'kg', 'pc', 'pcs'}.contains(entry.unit.trim()) ||
              (entry.unit != 'kg' &&
                  (entry.quantity % 1 != 0 ||
                      entry.avgKgPerPiece == null ||
                      !entry.avgKgPerPiece!.isFinite ||
                      entry.avgKgPerPiece! <= 0 ||
                      (entry.pieceWeightsKg.isNotEmpty &&
                          (entry.pieceWeightsKg.length != entry.quantity.toInt() ||
                              entry.pieceWeightsKg.any((weight) => !weight.isFinite || weight <= 0))))),
        )) {
      throw ArgumentError('Received quantities and costs must be valid.');
    }
    if (source.trim().isEmpty || reason.trim().isEmpty) {
      throw ArgumentError('A stock source and reason are required.');
    }
    final userId = _userId;
    final now = Timestamp.now();
    final productReferences = {
      for (final productId in entries.map((entry) => entry.productId).toSet())
        productId: _products.doc(productId),
    };
    final receiptReferences = [
      for (final _ in entries) (batch: _batches.doc(), log: _logs.doc()),
    ];
    final registrationReference = completeRegistrationId == null
        ? null
        : _slaughterRecords.doc(completeRegistrationId);
    String? registrationPhotoUrl;
    String? registrationPhotoPublicId;
    final batchIds = <String>[];
    batchIds.addAll(receiptReferences.map((references) => references.batch.id));
    await _firestore.runTransaction((transaction) async {
      if (registrationReference != null) {
        final registrationSnapshot = await transaction.get(
          registrationReference,
        );
        if (!registrationSnapshot.exists ||
            registrationSnapshot.data()?['status'] != 'pending') {
          throw StateError('This live pig batch is no longer pending.');
        }
        final registrationData = registrationSnapshot.data()!;
        registrationPhotoUrl =
            registrationData['photoUrl'] as String? ??
            registrationData['documentationUrl'] as String?;
        registrationPhotoPublicId =
            registrationData['photoPublicId'] as String?;
      }
      for (final reference in productReferences.values) {
        final productSnapshot = await transaction.get(reference);
        if (!productSnapshot.exists ||
            productSnapshot.data()?['isArchived'] != false) {
          throw StateError('Stock can only be received for an active product.');
        }
      }
      for (var index = 0; index < entries.length; index++) {
        final entry = entries[index];
        final references = receiptReferences[index];
        if (entry.pricePerKgCentavos != null) {
          transaction.update(productReferences[entry.productId]!, {
            'pricePerKgCentavos': entry.pricePerKgCentavos,
            'lastPricePerKgCentavos': entry.pricePerKgCentavos,
            'updatedAt': now,
            'updatedByUserId': userId,
          });
        }
        transaction.set(references.batch, {
          'productId': entry.productId,
          'quantity': entry.quantity,
          'remainingQuantity': entry.quantity,
          'source': source.trim(),
          'costCentavos': entry.costCentavos,
          'unit': entry.unit.trim(),
          if (entry.avgKgPerPiece != null) 'avgKgPerPiece': entry.avgKgPerPiece,
          if (entry.pieceWeightsKg.isNotEmpty) 'pieceWeightsKg': entry.pieceWeightsKg,
          if (entry.pieceWeightsKg.isNotEmpty)
            'remainingPieceWeightsKg': entry.pieceWeightsKg,
          'supplierId': ?entry.supplierId,
          if (entry.deliveryDate != null)
            'deliveryDate': Timestamp.fromDate(entry.deliveryDate!),
          'referenceId': ?referenceId,
          'batchId': stockBatchId ?? referenceId ?? references.batch.id,
          if ((photoUrl ?? registrationPhotoUrl)?.isNotEmpty == true)
            'photoUrl': photoUrl ?? registrationPhotoUrl,
          if ((photoPublicId ?? registrationPhotoPublicId)?.isNotEmpty == true)
            'photoPublicId': photoPublicId ?? registrationPhotoPublicId,
          if (entry.pricePerKgCentavos != null)
            'pricePerKgCentavos': entry.pricePerKgCentavos,
          if (entry.costBasisPerKgCentavos != null)
            'costBasisPerKgCentavos': entry.costBasisPerKgCentavos,
          if (entry.pricePerKgCentavos != null)
            'priceHistory': [
              {
                'pricePerKgCentavos': entry.pricePerKgCentavos,
                'changedAt': now,
                'reason': 'Initial',
                'by': userId,
              },
            ],
          'isArchived': false,
          'createdAt': now,
          'updatedAt': now,
          'updatedByUserId': userId,
        });
        transaction.set(references.log, {
          'batchId': references.batch.id,
          'productId': entry.productId,
          'type': InventoryLogType.inStock.wireValue,
          'quantity': entry.quantity,
          'reason': reason.trim(),
          'referenceId': ?referenceId,
          'timestamp': now,
          'userId': userId,
        });
      }
      if (registrationReference != null) {
        transaction.update(registrationReference, {
          'status': 'completed',
          'currentStep': 4,
          ...?completionFields,
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedByUserId': userId,
        });
      }
    });
    return batchIds;
  }

  Future<String> receiveSupplierDelivery({
    required String productId,
    required double quantity,
    required int costCentavos,
    required String supplierId,
    DateTime? deliveryDate,
    String? deliveryId,
    String unit = 'kg',
    double? avgKgPerPiece,
    int? sellingPricePerKgCentavos,
    int? costBasisPerKgCentavos,
    String? photoUrl,
    String? photoPublicId,
  }) => receiveStock(
    productId: productId,
    quantity: quantity,
    source: 'Supplier',
    costCentavos: costCentavos,
    reason: 'Supplier Delivery',
    referenceId: deliveryId ?? supplierId,
    supplierId: supplierId,
    deliveryDate: deliveryDate,
    unit: unit,
    avgKgPerPiece: avgKgPerPiece,
    sellingPricePerKgCentavos: sellingPricePerKgCentavos,
    costBasisPerKgCentavos: costBasisPerKgCentavos,
    photoUrl: photoUrl,
    photoPublicId: photoPublicId,
  );

  Future<String> receiveLivePigYield({
    required String productId,
    required double quantity,
    required int costCentavos,
    required String slaughterBatchId,
    String unit = 'kg',
    double? avgKgPerPiece,
  }) => receiveStock(
    productId: productId,
    quantity: quantity,
    source: 'Own Slaughter',
    costCentavos: costCentavos,
    reason: 'Live Pig Yield',
    referenceId: slaughterBatchId,
    unit: unit,
    avgKgPerPiece: avgKgPerPiece,
  );

  Future<List<String>> receiveLivePigYieldEntries({
    required List<StockReceiptEntry> entries,
    required String slaughterBatchId,
    String? completeRegistrationId,
    Map<String, dynamic>? completionFields,
  }) => receiveStockEntries(
    entries: entries,
    source: 'Own Slaughter',
    reason: 'Live Pig Yield',
    referenceId: slaughterBatchId,
    completeRegistrationId: completeRegistrationId,
    completionFields: completionFields,
    stockBatchId: slaughterBatchId,
  );

  Future<void> migrateExistingLotPricesOnce() async {
    final marker = paths.migrations().doc('inventoryLotPricesV1');
    final markerSnapshot = await marker.get();
    if (markerSnapshot.exists) return;

    final batches = await _batches.get();
    final productIds = batches.docs
        .map((doc) => doc.data()['productId'] as String?)
        .whereType<String>()
        .toSet();
    final productPrices = <String, int>{};
    for (final productId in productIds) {
      final product = await _products.doc(productId).get();
      if (product.exists) {
        final productData = product.data()!;
        final sellUnit =
            productData['sellUnit'] as String? ??
            productData['unit'] as String? ??
            'kg';
        productPrices[productId] =
            (productData['pricePerKgCentavos'] as num?)?.toInt() ??
            (sellUnit == 'kg'
                ? (productData['priceCentavos'] as num?)?.toInt() ??
                      (productData['sellingPrice'] as num?)?.toInt()
                : null) ??
            0;
      }
    }

    final batch = _firestore.batch();
    for (final lot in batches.docs) {
      final data = lot.data();
      if (data['pricePerKgCentavos'] != null) continue;
      final productId = data['productId'] as String? ?? '';
      batch.update(lot.reference, {
        'pricePerKgCentavos': productPrices[productId] ?? 0,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    batch.set(marker, {
      'completedAt': FieldValue.serverTimestamp(),
      'version': 1,
    });
    await batch.commit();
  }

  Future<void> updateLotSellingPrice({
    required String batchId,
    required int pricePerKgCentavos,
    required String reason,
    String? note,
  }) async {
    if (pricePerKgCentavos < 0) {
      throw ArgumentError('Lot selling price cannot be negative.');
    }
    final userId = _userId;
    final reference = _batches.doc(batchId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      if (!snapshot.exists) throw StateError('The stock lot no longer exists.');
      final data = snapshot.data()!;
      final history = data['priceHistory'] is List
          ? List<Map<String, dynamic>>.from(
              (data['priceHistory'] as List).whereType<Map>().map(
                (entry) => Map<String, dynamic>.from(entry),
              ),
            )
          : <Map<String, dynamic>>[];
      history.add({
        'pricePerKgCentavos': pricePerKgCentavos,
        'changedAt': Timestamp.now(),
        'reason': reason,
        'by': userId,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      });
      transaction.update(reference, {
        'pricePerKgCentavos': pricePerKgCentavos,
        'priceHistory': history,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedByUserId': userId,
      });
      final productId = data['productId'] as String?;
      if (productId != null) {
        transaction.update(_products.doc(productId), {
          'lastPricePerKgCentavos': pricePerKgCentavos,
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedByUserId': userId,
        });
      }
    });
  }

  Future<double> adjustStock({
    required String batchId,
    required double quantityChanged,
    required StockAdjustmentReason reason,
  }) async {
    if (!quantityChanged.isFinite || quantityChanged == 0) {
      throw ArgumentError('Adjustment quantity must be non-zero.');
    }
    if (quantityChanged > 0 &&
        reason != StockAdjustmentReason.countCorrection) {
      throw ArgumentError(
        'Positive adjustments are only valid for count corrections.',
      );
    }

    final userId = _userId;
    final batchReference = _batches.doc(batchId);
    final adjustmentReference = paths.stockAdjustments().doc();
    final logReference = _logs.doc();
    final now = DateTime.now();

    return _firestore.runTransaction<double>((transaction) async {
      final batchSnapshot = await transaction.get(batchReference);
      final data = batchSnapshot.data();
      if (data == null || !batchSnapshot.exists) {
        throw StateError('The inventory batch no longer exists.');
      }
      if (data['isArchived'] == true) {
        throw StateError('Archived batches cannot be adjusted.');
      }
      final productReference = _products.doc(data['productId'] as String);
      final productSnapshot = await transaction.get(productReference);
      if (!productSnapshot.exists ||
          productSnapshot.data()?['isArchived'] != false) {
        throw StateError('Archived products cannot be adjusted.');
      }
      final currentQuantity =
          (data['remainingQuantity'] as num?)?.toDouble() ?? 0;
      final nextQuantity = currentQuantity + quantityChanged;
      if (nextQuantity < 0) {
        throw StateError('Adjustment exceeds the remaining stock.');
      }
      final productId = data['productId'] as String;

      transaction.update(batchReference, {
        'remainingQuantity': nextQuantity,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedByUserId': userId,
      });
      transaction.set(adjustmentReference, {
        'batchId': batchId,
        'quantityChanged': quantityChanged,
        'reason': reason.wireValue,
        'date': Timestamp.fromDate(now),
        'adjustedByUserId': userId,
      });
      transaction.set(logReference, {
        'batchId': batchId,
        'productId': productId,
        'type': InventoryLogType.adjustment.wireValue,
        'quantity': quantityChanged,
        'reason': reason.label,
        'referenceId': adjustmentReference.id,
        'timestamp': Timestamp.fromDate(now),
        'userId': userId,
      });
      return nextQuantity < 0 ? 0 : nextQuantity;
    });
  }
}
