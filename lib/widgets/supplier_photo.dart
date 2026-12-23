import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';

class SupplierPhoto extends StatelessWidget {
  const SupplierPhoto({super.key, this.photoUrl, this.size = 44});

  final String? photoUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = photoUrl?.trim();
    if (url == null || url.isEmpty) return _placeholder;
    return ClipOval(
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder,
      ),
    );
  }

  Widget get _placeholder => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: AppColors.primary.withValues(alpha: 0.12),
      shape: BoxShape.circle,
    ),
    child: Icon(Icons.store_outlined, color: AppColors.primary, size: size * 0.52),
  );
}
