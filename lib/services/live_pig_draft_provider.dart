import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/services/cloudinary_service.dart';
import 'package:karnisiento/services/inventory_service.dart';

class LivePigDraftProvider extends ChangeNotifier with WidgetsBindingObserver {
  LivePigDraftProvider({
    required this.inventoryService,
    required this.cloudinaryService,
  }) {
    WidgetsBinding.instance.addObserver(this);
  }

  final InventoryService inventoryService;
  final CloudinaryService cloudinaryService;

  bool isActive = false;
  bool isCompleted = false;
  bool _isNew = false;
  bool _hasQueuedWrite = false;
  String registrationId = '';
  String batchCode = '';
  int currentStep = 1;
  DateTime purchaseDate = DateTime.now();
  DateTime slaughterDate = DateTime.now();
  bool purchaseDateTouched = false;
  bool slaughterDateTouched = false;
  String supplierId = '';
  String liveWeightInput = '';
  String purchaseCostInput = '';
  String carcassWeightInput = '';
  String slaughterFeesInput = '';
  String totalBatchCostInput = '';
  final Map<String, String> yieldInputs = {};
  final Map<String, List<String>> pieceWeightInputs = {};
  final Map<String, String> priceInputs = {};
  final Map<String, bool> notForSale = {};
  XFile? photoFile;
  Uint8List? photoBytes;
  String? photoUrl;
  String? photoPublicId;
  String? photoUploadError;
  bool isUploadingPhoto = false;
  bool photoNeedsUpload = false;

  bool get hasUserData =>
      purchaseDateTouched ||
      slaughterDateTouched ||
      supplierId.isNotEmpty ||
      liveWeightInput.trim().isNotEmpty ||
      purchaseCostInput.trim().isNotEmpty ||
      carcassWeightInput.trim().isNotEmpty ||
      slaughterFeesInput.trim().isNotEmpty ||
      totalBatchCostInput.trim().isNotEmpty ||
      yieldInputs.values.any((value) => value.trim().isNotEmpty) ||
      priceInputs.values.any((value) => value.trim().isNotEmpty) ||
      notForSale.values.any((value) => value) ||
      photoFile != null ||
      photoUrl != null;

  static int? parseCentavos(String input) {
    final match = RegExp(r'^(\d*)(?:\.(\d{0,2}))?$').firstMatch(input.trim());
    if (match == null) return null;
    final whole = match.group(1) ?? '';
    final fraction = match.group(2) ?? '';
    if (whole.isEmpty && fraction.isEmpty) return null;
    final wholeAmount = int.tryParse(whole.isEmpty ? '0' : whole);
    if (wholeAmount == null) return null;
    return wholeAmount * 100 + int.parse(fraction.padRight(2, '0'));
  }

  static String centavosToInput(int centavos) =>
      '${centavos ~/ 100}.${(centavos % 100).toString().padLeft(2, '0')}';

  void startNew() {
    _reset();
    final today = DateTime.now();
    isActive = true;
    _isNew = true;
    registrationId = inventoryService.newLivePigRegistrationId();
    final fallbackCode = InventoryService.fallbackLivePigBatchCode(today);
    batchCode = '';
    purchaseDate = today;
    slaughterDate = today;
    notifyListeners();
    unawaited(_resolveBatchCode(today, fallbackCode));
  }

  Future<void> _resolveBatchCode(DateTime date, String fallbackCode) async {
    final id = registrationId;
    final code = await inventoryService.nextLivePigBatchCode(
      date,
      fallbackCode: fallbackCode,
    );
    if (!isActive || registrationId != id || _hasQueuedWrite) return;
    batchCode = code;
    notifyListeners();
  }

  void resume(LivePigRegistration registration) {
    _reset();
    isActive = true;
    _hasQueuedWrite = true;
    registrationId = registration.id;
    batchCode = registration.batchCode;
    currentStep = registration.currentStep.clamp(1, 4).toInt();
    purchaseDate = registration.purchaseDate;
    supplierId = registration.supplierId;
    liveWeightInput =
        registration.draftFields['liveWeightInput'] ??
        (registration.liveWeightKg == 0
            ? ''
            : registration.liveWeightKg.toString());
    purchaseCostInput =
        registration.draftFields['purchaseCostInput'] ??
        (registration.purchaseCostCentavos == 0
            ? ''
            : centavosToInput(registration.purchaseCostCentavos));
    slaughterDate =
        _parseDate(registration.draftFields['slaughterDateInput']) ??
        registration.purchaseDate;
    purchaseDateTouched =
        registration.draftFields['purchaseDateTouched'] == 'true';
    slaughterDateTouched =
        registration.draftFields['slaughterDateTouched'] == 'true';
    carcassWeightInput = registration.draftFields['carcassWeightInput'] ?? '';
    slaughterFeesInput = registration.draftFields['slaughterFeesInput'] ?? '';
    totalBatchCostInput = registration.draftFields['totalBatchCostInput'] ?? '';
    photoUrl = registration.documentationUrl;
    photoPublicId = registration.photoPublicId;
    final localPhotoPath = registration.draftFields['photoLocalPath'];
    if (localPhotoPath != null && localPhotoPath.isNotEmpty) {
      final restoredPhoto = XFile(localPhotoPath);
      photoFile = restoredPhoto;
      photoNeedsUpload = true;
      photoUploadError = 'Photo not uploaded, Retry';
      unawaited(_restorePhotoPreview(restoredPhoto, registration.id));
    }
    for (final entry in registration.draftFields.entries) {
      if (entry.key.startsWith('yield:')) {
        yieldInputs[entry.key.substring('yield:'.length)] = entry.value;
      }
      if (entry.key.startsWith('pieceWeight:')) {
        final parts = entry.key.substring('pieceWeight:'.length).split(':');
        final index = parts.length == 2 ? int.tryParse(parts[1]) : null;
        if (index != null && index >= 0) {
          final weights = pieceWeightInputs.putIfAbsent(parts[0], () => []);
          while (weights.length <= index) { weights.add(''); }
          weights[index] = entry.value;
        }
      }
      if (entry.key.startsWith('price:')) {
        priceInputs[entry.key.substring('price:'.length)] = entry.value;
      }
      if (entry.key.startsWith('notForSale:')) {
        notForSale[entry.key.substring('notForSale:'.length)] =
            entry.value == 'true';
      }
    }
    notifyListeners();
  }

  Future<void> _restorePhotoPreview(XFile image, String registrationId) async {
    try {
      final bytes = await image.readAsBytes();
      if (!isActive || this.registrationId != registrationId) return;
      photoBytes = bytes;
      notifyListeners();
    } catch (error) {
      debugPrint('Could not restore local pig photo: $error');
    }
  }

  void _reset() {
    isActive = false;
    isCompleted = false;
    _isNew = false;
    _hasQueuedWrite = false;
    registrationId = '';
    batchCode = '';
    currentStep = 1;
    purchaseDate = DateTime.now();
    slaughterDate = DateTime.now();
    purchaseDateTouched = false;
    slaughterDateTouched = false;
    supplierId = '';
    liveWeightInput = '';
    purchaseCostInput = '';
    carcassWeightInput = '';
    slaughterFeesInput = '';
    totalBatchCostInput = '';
    yieldInputs.clear();
    pieceWeightInputs.clear();
    priceInputs.clear();
    notForSale.clear();
    photoFile = null;
    photoBytes = null;
    photoUrl = null;
    photoPublicId = null;
    photoUploadError = null;
    isUploadingPhoto = false;
    photoNeedsUpload = false;
  }

  void setCurrentStep(int step) {
    final nextStep = step.clamp(1, 4).toInt();
    if (currentStep == nextStep) return;
    currentStep = nextStep;
    notifyListeners();
  }

  void setPurchaseDate(DateTime date) {
    purchaseDate = date;
    purchaseDateTouched = true;
    notifyListeners();
  }

  void setSlaughterDate(DateTime date) {
    slaughterDate = date;
    slaughterDateTouched = true;
    notifyListeners();
  }

  void setSupplier(String? id) {
    supplierId = id ?? '';
    notifyListeners();
  }

  void setLiveWeight(String value) {
    liveWeightInput = value;
    notifyListeners();
  }

  void setPurchaseCost(String value) {
    purchaseCostInput = value;
    notifyListeners();
  }

  void setCarcassWeight(String value) {
    carcassWeightInput = value;
    notifyListeners();
  }

  void setSlaughterFees(String value) {
    slaughterFeesInput = value;
    notifyListeners();
  }

  void setTotalBatchCost(String value) {
    totalBatchCostInput = value;
    notifyListeners();
  }

  void setYield(String productId, String value) {
    yieldInputs[productId] = value;
    final count = int.tryParse(value.trim()) ?? 0;
    final weights = pieceWeightInputs.putIfAbsent(productId, () => []);
    while (weights.length < count) { weights.add(''); }
    while (weights.length > count) { weights.removeLast(); }
    notifyListeners();
  }

  void setPieceWeight(String productId, int index, String value) {
    final weights = pieceWeightInputs.putIfAbsent(productId, () => []);
    while (weights.length <= index) { weights.add(''); }
    weights[index] = value;
    notifyListeners();
  }

  void removeYield(String productId) {
    yieldInputs.remove(productId);
    pieceWeightInputs.remove(productId);
    priceInputs.remove(productId);
    notForSale.remove(productId);
    notifyListeners();
  }

  void populateDefaultYieldParts(Iterable<String> productIds) {
    for (final productId in productIds) {
      yieldInputs.putIfAbsent(productId, () => '');
    }
    notifyListeners();
  }

  void setPrice(String productId, String value) {
    priceInputs[productId] = value;
    notifyListeners();
  }

  void setNotForSale(String productId, bool value) {
    notForSale[productId] = value;
    if (value) priceInputs[productId] = '0.00';
    notifyListeners();
  }

  Future<void> setPhoto(XFile image) async {
    photoFile = image;
    photoNeedsUpload = true;
    photoUploadError = null;
    try {
      photoBytes = await image.readAsBytes();
    } catch (error) {
      photoUploadError = 'Photo not uploaded, Retry';
      debugPrint('Could not read selected pig photo: $error');
      notifyListeners();
      return;
    }
    notifyListeners();
    await uploadPhoto();
  }

  Future<void> uploadPhoto() async {
    final image = photoFile;
    if (image == null || isUploadingPhoto) return;
    isUploadingPhoto = true;
    photoUploadError = null;
    notifyListeners();
    try {
      final uploaded = await cloudinaryService.uploadPigPhoto(image);
      if (!identical(photoFile, image)) return;
      photoUrl = uploaded.url;
      photoPublicId = uploaded.publicId;
      photoNeedsUpload = false;
      photoUploadError = null;
      savePending(allowInactive: true);
    } catch (error) {
      if (identical(photoFile, image)) {
        photoUploadError = 'Photo not uploaded, Retry';
      }
      debugPrint('Live pig photo upload failed: $error');
    } finally {
      isUploadingPhoto = false;
      notifyListeners();
      if (photoFile != null && !identical(photoFile, image)) {
        unawaited(uploadPhoto());
      }
    }
  }

  void removePhoto() {
    photoFile = null;
    photoBytes = null;
    photoUrl = null;
    photoPublicId = null;
    photoUploadError = null;
    photoNeedsUpload = false;
    notifyListeners();
    savePending();
  }

  bool savePending({
    ValueChanged<Object>? onError,
    bool allowInactive = false,
  }) {
    if ((!isActive && !allowInactive) || isCompleted) return false;
    if (!hasUserData) {
      if (_hasQueuedWrite) {
        unawaited(
          inventoryService
              .deleteLivePigRegistrationDraft(registrationId)
              .catchError((Object error) => onError?.call(error)),
        );
        _hasQueuedWrite = false;
      }
      return false;
    }
    if (batchCode.isEmpty) {
      batchCode = InventoryService.fallbackLivePigBatchCode(purchaseDate);
      notifyListeners();
    }
    final fields = <String, String>{
      'liveWeightInput': liveWeightInput,
      'purchaseCostInput': purchaseCostInput,
      'carcassWeightInput': carcassWeightInput,
      'slaughterFeesInput': slaughterFeesInput,
      'totalBatchCostInput': totalBatchCostInput,
      'purchaseDateTouched': '$purchaseDateTouched',
      'slaughterDateTouched': '$slaughterDateTouched',
      'slaughterDateInput': DateFormat('yyyy-MM-dd').format(slaughterDate),
      'photoLocalPath': photoNeedsUpload ? photoFile?.path ?? '' : '',
      for (final entry in yieldInputs.entries)
        'yield:${entry.key}': entry.value,
      for (final entry in pieceWeightInputs.entries)
        for (var index = 0; index < entry.value.length; index++)
          'pieceWeight:${entry.key}:$index': entry.value[index],
      for (final entry in priceInputs.entries)
        'price:${entry.key}': entry.value,
      for (final entry in notForSale.entries)
        'notForSale:${entry.key}': '$entry.value',
    };
    final write = inventoryService.saveLivePigRegistrationDraft(
      id: registrationId,
      batchCode: batchCode,
      currentStep: currentStep,
      purchaseDate: purchaseDate,
      supplierId: supplierId,
      liveWeightInput: liveWeightInput,
      purchaseCostCentavos: parseCentavos(purchaseCostInput) ?? 0,
      draftFields: fields,
      photoUrl: photoUrl,
      photoPublicId: photoPublicId,
      isNew: _isNew,
    );
    _hasQueuedWrite = true;
    unawaited(
      write.then<void>(
        (_) => _isNew = false,
        onError: (Object error, StackTrace stackTrace) {
          onError?.call(error);
          debugPrint('Live pig draft write failed: $error');
        },
      ),
    );
    return true;
  }

  void markCompleted() {
    isCompleted = true;
    isActive = false;
    notifyListeners();
  }

  void leaveFlow() {
    isActive = false;
  }

  static DateTime? _parseDate(String? value) {
    if (value == null || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) savePending();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reset();
    super.dispose();
  }
}
