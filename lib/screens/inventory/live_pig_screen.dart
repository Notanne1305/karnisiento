import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/models/supplier.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/services/live_pig_draft_provider.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/widgets/add_supplier_dialog.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class LivePigScreen extends StatefulWidget {
  const LivePigScreen({super.key, this.initialRegistration, this.initialSupplierId});

  final LivePigRegistration? initialRegistration;
  final String? initialSupplierId;

  @override
  State<LivePigScreen> createState() => _LivePigScreenState();
}

class _LivePigScreenState extends State<LivePigScreen> {
  static const _addSupplierOption = '__add_new_supplier__';

  final _purchaseDateController = TextEditingController();
  final _weightController = TextEditingController();
  final _costController = TextEditingController();
  final _supplierKey = GlobalKey();
  final _weightKey = GlobalKey();
  final _costKey = GlobalKey();
  late final Stream<List<Supplier>> _suppliersStream;
  late final Stream<List<LivePigRegistration>> _registrationsStream;
  bool _editing = false;
  bool _addSupplierRequested = false;
  String? _supplierError;
  String? _weightError;
  String? _costError;
  String? _dateError;

  @override
  void initState() {
    super.initState();
    final service = context.read<InventoryService>();
    _suppliersStream = service.watchSuppliers();
    _registrationsStream = service.watchLivePigRegistrations();
    if (widget.initialRegistration != null) {
      final draft = context.read<LivePigDraftProvider>();
      draft.resume(widget.initialRegistration!);
      _editing = true;
      _syncControllers(draft);
      if (draft.currentStep >= 2) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _pushSlaughterDetails();
        });
      }
    }
  }

  @override
  void dispose() {
    _purchaseDateController.dispose();
    _weightController.dispose();
    _costController.dispose();
    super.dispose();
  }

  void _syncControllers(LivePigDraftProvider draft) {
    _purchaseDateController.text = DateFormat('MMM d, yyyy')
        .format(draft.purchaseDate);
    _weightController.text = draft.liveWeightInput;
    _costController.text = draft.purchaseCostInput;
  }

  void _startNewRegistration() {
    final draft = context.read<LivePigDraftProvider>()..startNew();
    if (widget.initialSupplierId != null) {
      draft.setSupplier(widget.initialSupplierId);
    }
    _syncControllers(draft);
    setState(() {
      _editing = true;
      _supplierError = null;
      _weightError = null;
      _costError = null;
      _dateError = null;
    });
  }

  void _editRegistration(LivePigRegistration registration) {
    final draft = context.read<LivePigDraftProvider>()..resume(registration);
    _syncControllers(draft);
    setState(() => _editing = true);
    if (draft.currentStep >= 2) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pushSlaughterDetails();
      });
    }
  }

  void _pushSlaughterDetails() {
    Navigator.pushNamed(context, AppRoutes.slaughterDetails);
  }

  Future<void> _selectPurchaseDate(LivePigDraftProvider draft) async {
    final date = await showDatePicker(
      context: context,
      initialDate: draft.purchaseDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (date != null && mounted) {
      draft.setPurchaseDate(date);
      _purchaseDateController.text = DateFormat('MMM d, yyyy').format(date);
      setState(() => _dateError = null);
    }
  }

  Future<void> _addSupplier() async {
    if (_addSupplierRequested) return;
    _addSupplierRequested = true;
    try {
      final id = await AddSupplierDialog.show(context);
      if (mounted && id != null) {
        context.read<LivePigDraftProvider>().setSupplier(id);
        setState(() => _supplierError = null);
      }
    } finally {
      _addSupplierRequested = false;
    }
  }

  bool _validate(LivePigDraftProvider draft) {
    final weight = double.tryParse(draft.liveWeightInput.trim());
    final costCentavos = LivePigDraftProvider.parseCentavos(
      draft.purchaseCostInput,
    );
    final today = DateTime.now();
    final isPurchaseDateInFuture =
        draft.purchaseDate.year > today.year ||
        (draft.purchaseDate.year == today.year &&
            draft.purchaseDate.month > today.month) ||
        (draft.purchaseDate.year == today.year &&
            draft.purchaseDate.month == today.month &&
            draft.purchaseDate.day > today.day);

    setState(() {
      _supplierError = draft.supplierId.isEmpty
          ? 'Supplier is required.'
          : null;
      _weightError = weight == null || !weight.isFinite || weight <= 0
          ? 'Enter a live weight greater than 0.'
          : null;
      _costError = costCentavos == null || costCentavos <= 0
          ? 'Enter a purchase cost greater than 0.'
          : null;
      _dateError = isPurchaseDateInFuture
          ? 'Purchase date cannot be in the future.'
          : null;
    });

    final invalidKey = _supplierError != null
        ? _supplierKey
        : _weightError != null
        ? _weightKey
        : _costError != null
        ? _costKey
        : null;
    if (invalidKey != null) {
      final targetContext = invalidKey.currentContext;
      if (targetContext != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (targetContext.mounted) {
            Scrollable.ensureVisible(
              targetContext,
              duration: const Duration(milliseconds: 250),
              alignment: 0.2,
            );
          }
        });
      }
      return false;
    }
    return _dateError == null;
  }

  void _saveAndContinue(LivePigDraftProvider draft) {
    if (!_validate(draft)) return;
    draft.setCurrentStep(2);
    draft.savePending(onError: _showWriteError);
    _pushSlaughterDetails();
  }

  Future<void> _showPhotoOptions(LivePigDraftProvider draft) async {
    final action = await showModalBottomSheet<_PhotoAction>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Add pig photo',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              _PhotoOption(
                icon: Icons.camera_alt_outlined,
                label: 'Take a photo',
                onTap: () => Navigator.pop(context, _PhotoAction.camera),
              ),
              _PhotoOption(
                icon: Icons.photo_library_outlined,
                label: 'Choose from gallery',
                onTap: () => Navigator.pop(context, _PhotoAction.gallery),
              ),
              if (draft.photoFile != null || draft.photoUrl != null)
                _PhotoOption(
                  icon: Icons.delete_outline,
                  label: 'Remove photo',
                  isDestructive: true,
                  onTap: () => Navigator.pop(context, _PhotoAction.remove),
                ),
              _PhotoOption(
                icon: Icons.close,
                label: 'Cancel',
                onTap: () => Navigator.pop(context, _PhotoAction.cancel),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || action == null || action == _PhotoAction.cancel) return;
    if (action == _PhotoAction.remove) {
      draft.removePhoto();
      return;
    }
    try {
      final image = await ImagePicker().pickImage(
        source: action == _PhotoAction.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (!mounted) return;
      if (image == null) {
        _showMessage('Photo selection cancelled.');
        return;
      }
      await draft.setPhoto(image);
    } on PlatformException catch (error) {
      final denied =
          error.code.toLowerCase().contains('permission') ||
          error.code.toLowerCase().contains('denied');
      _showMessage(
        denied ? 'Photo permission denied.' : 'Could not select that photo.',
      );
    } on Exception {
      _showMessage('Could not select that photo.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _showWriteError(Object error) {
    _showMessage('Could not sync pending batch: $error');
  }

  void _handlePop(LivePigDraftProvider draft, bool didPop) {
    if (!didPop || !_editing) return;
    final messenger = ScaffoldMessenger.of(context);
    draft.setCurrentStep(1);
    final saved = draft.savePending(
      onError: (error) {
        messenger.showSnackBar(
          SnackBar(content: Text('Could not sync pending batch: $error')),
        );
      },
    );
    if (saved) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        messenger.showSnackBar(
          SnackBar(content: Text('Saved as pending: ${draft.batchCode}')),
        );
      });
    }
    draft.leaveFlow();
  }

  @override
  Widget build(BuildContext context) {
    final draft = context.watch<LivePigDraftProvider>();
    return PopScope<Object?>(
      onPopInvokedWithResult: (didPop, _) => _handlePop(draft, didPop),
      child: Scaffold(
        appBar: const KarniAppBar(title: 'Live Pig Registration'),
        body: SafeArea(
          child: StreamBuilder<List<Supplier>>(
            stream: _suppliersStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text('Could not load suppliers: ${snapshot.error}'),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return _editing
                  ? _buildForm(snapshot.data!, draft)
                  : _buildRegistrations(snapshot.data!);
            },
          ),
        ),
        bottomNavigationBar: _editing
            ? SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ElevatedButton(
                    onPressed: () => _saveAndContinue(draft),
                    child: const Text('Save & Continue'),
                  ),
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildRegistrations(List<Supplier> suppliers) {
    return StreamBuilder<List<LivePigRegistration>>(
      stream: _registrationsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text('Could not load live pig batches: ${snapshot.error}'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final registrations = snapshot.data!;
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            const Text(
              'Choose a pending batch to resume, or start a new registration.',
              style: TextStyle(color: AppColors.textMuted),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _startNewRegistration,
              icon: const Icon(Icons.add),
              label: const Text('Create New Batch'),
            ),
            const SizedBox(height: 16),
            if (registrations.isEmpty)
              const SectionCard(
                child: Text(
                  'No live pig batches yet. Create a batch to begin.',
                ),
              ),
            ...registrations.map((registration) {
              final supplierName = suppliers
                  .where((supplier) => supplier.id == registration.supplierId)
                  .map((supplier) => supplier.name)
                  .firstOrNull;
              final pending = registration.status == 'pending';
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SectionCard(
                  padding: 0,
                  child: ListTile(
                    title: Text(
                      registration.batchCode,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${DateFormat('MMM d, yyyy').format(registration.purchaseDate)}'
                      '${supplierName == null ? '' : ' · $supplierName'}',
                    ),
                    trailing: StatusPill(
                      pending ? 'Pending' : 'Completed',
                      kind: pending ? 'partial' : 'paid',
                    ),
                    onTap: pending
                        ? () => _editRegistration(registration)
                        : null,
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Widget _buildForm(List<Supplier> suppliers, LivePigDraftProvider draft) {
    final supplierId =
        suppliers.any((supplier) => supplier.id == draft.supplierId)
        ? draft.supplierId
        : null;
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepHeader(step: 1, title: 'Pig details'),
          const SizedBox(height: 14),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  label: draft.batchCode.isEmpty
                      ? 'Generating batch ID'
                      : 'Batch ID ${draft.batchCode}',
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          draft.batchCode.isEmpty
                              ? 'Preparing batch ID…'
                              : 'Batch ${draft.batchCode}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const StatusPill('Pending', kind: 'partial'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Purchase Date',
                  controller: _purchaseDateController,
                  readOnly: true,
                  onTap: () => _selectPurchaseDate(draft),
                  errorText: _dateError,
                ),
                const SizedBox(height: 10),
                Container(
                  key: _supplierKey,
                  child: AppDropdownField<String>(
                    key: ValueKey('supplier:$supplierId'),
                    label: 'Supplier',
                    value: supplierId,
                    hint: 'Select supplier',
                    errorText: _supplierError,
                    items: [
                      ...suppliers.map(
                        (supplier) => DropdownMenuItem(
                          value: supplier.id,
                          child: Text(supplier.name),
                        ),
                      ),
                      const DropdownMenuItem(
                        value: _addSupplierOption,
                        child: Text('Add New Supplier'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == _addSupplierOption) {
                        _addSupplier();
                      } else {
                        draft.setSupplier(value);
                        setState(() => _supplierError = null);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  key: _weightKey,
                  child: AppTextField(
                    label: 'Live Weight',
                    controller: _weightController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    suffixText: 'kg',
                    inputFormatters: [DecimalTextInputFormatter()],
                    errorText: _weightError,
                    onChanged: (value) {
                      draft.setLiveWeight(value);
                      if (_weightError != null) {
                        setState(() => _weightError = null);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  key: _costKey,
                  child: AppTextField(
                    label: 'Purchase Cost',
                    controller: _costController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    prefixText: '₱ ',
                    inputFormatters: [DecimalTextInputFormatter()],
                    errorText: _costError,
                    onChanged: (value) {
                      draft.setPurchaseCost(value);
                      if (_costError != null) {
                        setState(() => _costError = null);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Pig photo (optional)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (draft.photoBytes != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.memory(
                      draft.photoBytes!,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  )
                else if (draft.photoUrl != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      draft.photoUrl!,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          'Previously uploaded photo is unavailable.',
                        ),
                      ),
                    ),
                  )
                else
                  const Text(
                    'Attach a photo for this batch, if available.',
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                if (draft.isUploadingPhoto) ...[
                  const SizedBox(height: 10),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 6),
                  const Text('Uploading photo…'),
                ],
                if (draft.photoUploadError != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          draft.photoUploadError!,
                          style: const TextStyle(color: AppColors.debtFg),
                        ),
                      ),
                      TextButton(
                        onPressed: draft.isUploadingPhoto
                            ? null
                            : draft.uploadPhoto,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _showPhotoOptions(draft),
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(
                    draft.photoFile == null && draft.photoUrl == null
                        ? 'Upload Pig Photo'
                        : 'Replace Photo',
                  ),
                ),
                if (draft.photoFile != null || draft.photoUrl != null)
                  TextButton.icon(
                    onPressed: draft.removePhoto,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Remove'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _PhotoAction { camera, gallery, remove, cancel }

class _PhotoOption extends StatelessWidget {
  const _PhotoOption({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final color = isDestructive ? AppColors.debtFg : AppColors.text;
    return SizedBox(
      height: 48,
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 12),
            Text(label, style: TextStyle(color: color)),
          ],
        ),
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.step, required this.title});

  final int step;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Step $step: $title',
          style: const TextStyle(
            color: AppColors.textMuted,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: List.generate(
            3,
            (index) => Expanded(
              child: Container(
                height: 4,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: index < step
                      ? AppColors.primary
                      : AppColors.neutralFill,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
