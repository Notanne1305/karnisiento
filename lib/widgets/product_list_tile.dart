import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/default_parts.dart';

/// Product picture shown across the app: the uploaded Cloudinary photo when
/// present, the bundled asset for default parts, otherwise a placeholder.
///
/// Missing or failed images fall back to the icon on an
/// [AppColors.photoPlaceholder] background so the layout never breaks.
class ProductPhoto extends StatelessWidget {
  const ProductPhoto({
    super.key,
    required this.photoUrl,
    required this.name,
    this.size = 44,
    this.radius = 10,
  });

  final String? photoUrl;
  final String name;
  final double size;
  final double radius;

  String? get _assetPath => DefaultParts.assetImagePathForName(name);

  @override
  Widget build(BuildContext context) {
    final url = photoUrl;
    if (url != null && url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            final assetPath = _assetPath;
            if (assetPath == null) return _photoPlaceholder;
            return Image.asset(
              assetPath,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: _photoErrorBuilder,
            );
          },
        ),
      );
    }
    final assetPath = _assetPath;
    if (assetPath != null && assetPath.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.asset(
          assetPath,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: _photoErrorBuilder,
        ),
      );
    }
    return _photoPlaceholder;
  }

  Widget _photoErrorBuilder(
    BuildContext context,
    Object error,
    StackTrace? stackTrace,
  ) => _photoPlaceholder;

  Widget get _photoPlaceholder => Container(
    width: size,
    height: size,
    color: AppColors.photoPlaceholder,
    alignment: Alignment.center,
    child: Icon(
      Icons.set_meal_outlined,
      color: AppColors.primary,
      size: size * 0.55,
    ),
  );
}

/// A product row: 44 px rounded image, two text lines, right-aligned figures.
class ProductListTile extends StatelessWidget {
  const ProductListTile({
    super.key,
    required this.photoUrl,
    required this.name,
    this.subtitle,
    this.trailingTop,
    this.pill,
    this.trailingBottom,
    this.onTap,
  });

  final String? photoUrl;
  final String name;
  final String? subtitle;
  final Widget? trailingTop;
  final Widget? pill;
  final Widget? trailingBottom;
  final VoidCallback? onTap;

  static const double _imageSize = 44;
  static const double _minTapHeight = 48;

  @override
  Widget build(BuildContext context) {
    final trailing = <Widget>[];
    if (trailingTop != null) trailing.add(trailingTop!);
    if (pill != null) trailing.add(pill!);
    if (trailingBottom != null) trailing.add(trailingBottom!);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _minTapHeight),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ProductPhoto(
                photoUrl: photoUrl,
                name: name,
                size: _imageSize,
                radius: 10,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (trailing.isNotEmpty)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: trailing,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
