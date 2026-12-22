import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/services/live_pig_draft_provider.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class SlaughterDetailsScreen extends StatefulWidget {
  const SlaughterDetailsScreen({super.key});

  @override
  State<SlaughterDetailsScreen> createState() => _SlaughterDetailsScreenState();
}

class _SlaughterDetailsScreenState extends State<SlaughterDetailsScreen> {
  final _dateController = TextEditingController();
  final _liveWeightController = TextEditingController();
  final _feesController = TextEditingController();
  String? _feesError;
  String? _dateError;
  bool _didResume = false;

  @override
  void initState() {
    super.initState();
    final draft = context.read<LivePigDraftProvider>();
    _liveWeightController.text = draft.liveWeightInput;
    _feesController.text = draft.slaughterFeesInput;
    _dateController.text = DateFormat('MMM d, yyyy')
        .format(draft.slaughterDate);
    if (draft.currentStep < 2) draft.setCurrentStep(2);
  }

  @override
  void dispose() {
    _dateController.dispose();
    _liveWeightController.dispose();
    _feesController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(LivePigDraftProvider draft) async {
    final date = await showDatePicker(
      context: context,
      initialDate: draft.slaughterDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (date != null && mounted) {
      draft.setSlaughterDate(date);
      _dateController.text = DateFormat('MMM d, yyyy').format(date);
      setState(() => _dateError = null);
    }
  }

  bool _validate(LivePigDraftProvider draft) {
    final feesText = draft.slaughterFeesInput.trim();
    final fees = feesText.isEmpty
        ? 0
        : LivePigDraftProvider.parseCentavos(feesText);
    final today = DateTime.now();
    final futureDate = draft.slaughterDate.isAfter(
      DateTime(today.year, today.month, today.day, 23, 59, 59),
    );
    setState(() {
      _feesError = fees == null || fees < 0
          ? 'Enter valid processing fees.'
          : null;
      _dateError = futureDate
          ? 'Slaughter date cannot be in the future.'
          : null;
    });
    return _feesError == null && _dateError == null;
  }

  void _saveAndContinue(LivePigDraftProvider draft) {
    if (!_validate(draft)) return;
    draft.setCurrentStep(3);
    draft.savePending(onError: _showWriteError);
    Navigator.pushNamed(context, AppRoutes.meatYield);
  }

  void _showWriteError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not sync pending batch: $error')),
    );
  }

  void _handlePop(LivePigDraftProvider draft, bool didPop) {
    if (!didPop) return;
    final messenger = ScaffoldMessenger.of(context);
    draft.setCurrentStep(1);
    if (draft.savePending(
      onError: (error) => messenger.showSnackBar(
        SnackBar(content: Text('Could not sync pending batch: $error')),
      ),
    )) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        messenger.showSnackBar(
          SnackBar(content: Text('Saved as pending: ${draft.batchCode}')),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = context.watch<LivePigDraftProvider>();
    if (!_didResume && draft.currentStep >= 4) {
      _didResume = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pushNamed(context, AppRoutes.setPrices);
      });
    } else if (!_didResume && draft.currentStep >= 3) {
      _didResume = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pushNamed(context, AppRoutes.meatYield);
      });
    }
    final purchaseCostCentavos =
        LivePigDraftProvider.parseCentavos(draft.purchaseCostInput) ?? 0;
    final feesCentavos =
        LivePigDraftProvider.parseCentavos(draft.slaughterFeesInput) ?? 0;
    final totalCostCentavos = purchaseCostCentavos + feesCentavos;

    return PopScope<Object?>(
      onPopInvokedWithResult: (didPop, _) => _handlePop(draft, didPop),
      child: Scaffold(
        appBar: const KarniAppBar(title: 'Slaughter Details'),
        body: SafeArea(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _StepHeader(),
                const SizedBox(height: 14),
                SectionCard(
                  child: Column(
                    children: [
                      AppTextField(
                        label: 'Slaughter Date',
                        controller: _dateController,
                        readOnly: true,
                        onTap: () => _selectDate(draft),
                        errorText: _dateError,
                      ),
                      const SizedBox(height: 10),
                      AppTextField(
                        label: 'Live Weight',
                        controller: _liveWeightController,
                        readOnly: true,
                        suffixText: 'kg',
                      ),
                      const SizedBox(height: 10),
                      AppTextField(
                        label: 'Slaughter and Processing Fees',
                        controller: _feesController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        prefixText: '₱ ',
                        inputFormatters: [DecimalTextInputFormatter()],
                        errorText: _feesError,
                        onChanged: (value) {
                          draft.setSlaughterFees(value);
                          if (_feesError != null) {
                            setState(() => _feesError = null);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Total Batch Cost',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                      Text(
                        '₱${LivePigDraftProvider.centavosToInput(totalCostCentavos)}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ElevatedButton(
              onPressed: () => _saveAndContinue(draft),
              child: const Text('Save & Continue'),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Step 2: Slaughter details',
          style: TextStyle(
            color: AppColors.textMuted,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: List.generate(
            4,
            (index) => Expanded(
              child: Container(
                height: 4,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: index < 2 ? AppColors.primary : AppColors.neutralFill,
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
