import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:karnisiento/services/cloudinary_service.dart';
import 'package:karnisiento/services/sales_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

import 'receipt_screen.dart';

class OutstandingPaymentScreen extends StatefulWidget {
  const OutstandingPaymentScreen({
    super.key,
    required this.transactionId,
    required this.balance,
  });
  final String transactionId;
  final int balance;

  static Future<bool> open(
    BuildContext context,
    String id,
    int balance,
  ) async =>
      await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              OutstandingPaymentScreen(transactionId: id, balance: balance),
        ),
      ) ??
      false;

  @override
  State<OutstandingPaymentScreen> createState() =>
      _OutstandingPaymentScreenState();
}

class _OutstandingPaymentScreenState extends State<OutstandingPaymentScreen> {
  late final TextEditingController _amount;
  final _reference = TextEditingController();
  String _method = 'Cash';
  XFile? _photo;
  Uint8List? _preview;
  String? _uploaded;
  bool _verified = false;
  bool _saving = false;
  bool _summary = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: (widget.balance / 100).toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  int? get _received {
    final value = double.tryParse(_amount.text.trim());
    if (value == null || !value.isFinite || value <= 0 || value > 1000000000) {
      return null;
    }
    final cents = value * 100;
    if ((cents - cents.round()).abs() > 0.000001) return null;
    return cents.round();
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final photo = await ImagePicker().pickImage(
        source: source,
        imageQuality: 80,
      );
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo = photo;
        _preview = bytes;
        _uploaded = null;
        _verified = false;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open the photo.');
    }
  }

  void _review() {
    final received = _received;
    if (received == null || (_method == 'GCash' && received > widget.balance)) {
      setState(() => _error = 'Enter a valid amount received.');
      return;
    }
    if (_method == 'GCash' && (_photo == null || !_verified)) {
      setState(
        () => _error =
            'Attach the reference photo and verify the GCash transaction.',
      );
      return;
    }
    setState(() {
      _error = null;
      _summary = true;
    });
  }

  Future<void> _save() async {
    final received = _received!;
    final applied = received > widget.balance ? widget.balance : received;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_method == 'GCash' && _uploaded == null) {
        _uploaded = (await CloudinaryService().uploadPaymentPhoto(_photo!)).url;
      }
      if (!mounted) return;
      final receipt = await context
          .read<SalesService>()
          .recordOutstandingPayment(
            transactionId: widget.transactionId,
            amountCentavos: applied,
            method: _method,
            cashReceivedCentavos: _method == 'Cash' ? received : null,
            reference: _method == 'GCash' && _reference.text.trim().isNotEmpty
                ? _reference.text.trim()
                : null,
            photoUrl: _method == 'GCash' ? _uploaded : null,
          );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ReceiptScreen(paymentReceipt: receipt),
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is StateError
              ? error.message
              : 'Could not save payment. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final received = _received ?? 0;
    final applied = received > widget.balance ? widget.balance : received;
    return PopScope(
      canPop: !_saving && !_summary,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving && _summary) setState(() => _summary = false);
      },
      child: Scaffold(
        appBar: KarniAppBar(
          title: _summary ? 'Payment Summary' : 'Pay Outstanding Balance',
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Text(
                _summary ? 'Step 4: Summary' : 'Step 3: Payment',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < 4; i++)
                    Expanded(
                      child: Container(
                        height: 4,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          color: i < (_summary ? 4 : 3)
                              ? AppColors.primary
                              : AppColors.photoPlaceholder,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Transaction ${widget.transactionId}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text('Outstanding balance: ${formatPeso(widget.balance)}'),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (!_summary)
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Payment method',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final method in ['Cash', 'GCash'])
                            ChoiceChip(
                              label: Text(method),
                              selected: _method == method,
                              selectedColor: AppColors.primary,
                              labelStyle: TextStyle(
                                color: _method == method
                                    ? AppColors.onPrimary
                                    : AppColors.text,
                              ),
                              onSelected: (_) => setState(() {
                                _method = method;
                                _error = null;
                                _amount.text = (widget.balance / 100)
                                    .toStringAsFixed(2);
                              }),
                            ),
                        ],
                      ),
                      TextField(
                        controller: _amount,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Amount received',
                          prefixText: '₱ ',
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      if (_method == 'Cash')
                        Text('Change: ${formatPeso(received - applied)}'),
                      if (applied < widget.balance)
                        Text(
                          'Remaining balance: ${formatPeso(widget.balance - applied)}',
                        ),
                      if (_method == 'GCash') ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: _reference,
                                decoration: const InputDecoration(
                                  labelText: 'Reference number (optional)',
                                ),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () => _pick(ImageSource.camera),
                                    icon: const Icon(Icons.camera_alt_outlined),
                                    label: const Text('Take photo'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () => _pick(ImageSource.gallery),
                                    icon: const Icon(Icons.photo_library_outlined),
                                    label: const Text('Choose photo'),
                                  ),
                                ],
                              ),
                              if (_preview != null) ...[
                                const SizedBox(height: 12),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    height: 200,
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(8),
                                    color: AppColors.photoPlaceholder,
                                    child: Image.memory(_preview!, fit: BoxFit.contain),
                                  ),
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    onPressed: () => setState(() {
                                      _photo = null;
                                      _preview = null;
                                      _uploaded = null;
                                      _verified = false;
                                    }),
                                    icon: const Icon(Icons.delete_outline),
                                    label: const Text('Remove photo'),
                                  ),
                                ),
                              ],
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                controlAffinity: ListTileControlAffinity.leading,
                                value: _verified,
                                onChanged: _photo == null
                                    ? null
                                    : (v) => setState(() => _verified = v ?? false),
                                title: const Text('Verified in GCash Transactions'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                )
              else
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Payment method: $_method'),
                      Text('Amount received: ${formatPeso(received)}'),
                      Text('Applied to balance: ${formatPeso(applied)}'),
                      if (_method == 'Cash')
                        Text('Change: ${formatPeso(received - applied)}'),
                      Text(
                        'Remaining balance: ${formatPeso(widget.balance - applied)}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: AppColors.debtFg),
                  ),
                ),
              if (_summary) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.onPrimary,
                    minimumSize: const Size.fromHeight(54),
                  ),
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text(_saving ? 'Saving…' : 'Confirm Transaction'),
                ),
              ],
            ],
          ),
        ),
        bottomNavigationBar: _summary
            ? null
            : SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      if (_summary) ...[
                        OutlinedButton(
                          onPressed: _saving
                              ? null
                              : () => setState(() => _summary = false),
                          child: const Text('Back'),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton(
                          onPressed: _saving
                              ? null
                              : _summary
                              ? _save
                              : _review,
                          child: Text(
                            _saving
                                ? 'Saving…'
                                : _summary
                                ? 'Confirm Transaction'
                                : 'Continue',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
