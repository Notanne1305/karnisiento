import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/supplier.dart';
import 'package:karnisiento/screens/suppliers/supplier_list_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:provider/provider.dart';

class _SupplierService implements InventoryService {
  final _changes = StreamController<List<Supplier>>.broadcast();
  final _suppliers = <Supplier>[];

  void _publish() => _changes.add(List.of(_suppliers));
  void dispose() => _changes.close();

  @override
  Stream<List<Supplier>> watchSuppliers() => Stream.multi((controller) {
    final subscription = _changes.stream.listen(controller.add);
    controller.add(List.of(_suppliers));
    controller.onCancel = subscription.cancel;
  });

  @override
  Stream<List<InventoryBatch>> watchSupplierLots(String id) =>
      Stream.value(const []);

  @override
  Future<String> createSupplier({
    required String name,
    String? contactInfo,
  }) async {
    _suppliers.add(
      Supplier(
        id: 's${_suppliers.length + 1}',
        name: name,
        contactInfo: contactInfo,
      ),
    );
    _publish();
    return _suppliers.last.id;
  }

  @override
  Future<void> updateSupplier({
    required String id,
    required String name,
    String? contactInfo,
  }) async {
    _suppliers[_suppliers.indexWhere((s) => s.id == id)] = Supplier(
      id: id,
      name: name,
      contactInfo: contactInfo,
    );
    _publish();
  }

  @override
  Future<void> archiveSupplier(String id) async {
    _suppliers.removeWhere((s) => s.id == id);
    _publish();
  }

  @override
  Future<void> deleteSupplier(String id) => archiveSupplier(id);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('permanently delete an unreferenced supplier', (tester) async {
    final service = _SupplierService();
    await service.createSupplier(name: 'Farm Supply');
    addTearDown(service.dispose);
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: service,
        child: MaterialApp(
          home: const SupplierListScreen(),
          onGenerateRoute: AppRoutes.onGenerateRoute,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Farm Supply'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete Supplier Permanently'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Supplier Permanently'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Farm Supply');
    await tester.pump();
    await tester.tap(find.text('Delete permanently').last);
    await tester.pumpAndSettle();
    expect(find.text('No suppliers yet'), findsOneWidget);
  });

  testWidgets('create, edit and archive a supplier', (tester) async {
    final service = _SupplierService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: service,
        child: MaterialApp(
          home: const SupplierListScreen(),
          onGenerateRoute: AppRoutes.onGenerateRoute,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No suppliers yet'), findsOneWidget);
    await tester.tap(find.byTooltip('Add supplier'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Farm Supply');
    await tester.enterText(find.byType(TextFormField).last, 'Ana 123');
    await tester.tap(find.text('Add Supplier').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Farm Supply'));
    await tester.pumpAndSettle();
    expect(find.text('Ana 123'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Farm Wholesale');
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(find.text('Farm Wholesale'), findsOneWidget);
    await tester.ensureVisible(find.text('Archive Supplier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive Supplier'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Farm Wholesale');
    await tester.pump();
    await tester.tap(find.text('Archive').last);
    await tester.pumpAndSettle();
    expect(find.text('No suppliers yet'), findsOneWidget);
  });
}
