import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';

/// Reusable circular floating action button for primary list-add actions.
///
/// Automatically hides while the on-screen keyboard is open so it does not
/// cover search results or input fields (even when hosted inside a parent shell
/// Scaffold that consumes bottom viewInsets).
class AddFab extends StatefulWidget {
  const AddFab({
    super.key,
    required this.onPressed,
    required this.tooltip,
    this.heroTag,
  });

  final VoidCallback? onPressed;
  final String tooltip;
  final Object? heroTag;

  @override
  State<AddFab> createState() => _AddFabState();
}

class _AddFabState extends State<AddFab> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaQueryBottom = MediaQuery.viewInsetsOf(context).bottom;
    final viewBottom = View.maybeOf(context)?.viewInsets.bottom ?? 0.0;
    if (mediaQueryBottom > 0 || viewBottom > 0) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      width: 56,
      height: 56,
      child: FloatingActionButton(
        heroTag: widget.heroTag,
        tooltip: widget.tooltip,
        onPressed: widget.onPressed,
        shape: const CircleBorder(),
        elevation: 4,
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }
}
