import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

Future<XFile?> pickCustomerPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.camera_alt_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;
  return ImagePicker().pickImage(source: source, imageQuality: 80);
}

class CustomerAvatar extends StatelessWidget {
  const CustomerAvatar({super.key, this.photoUrl, this.radius = 22});
  final String? photoUrl;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipOval(
    child: SizedBox(
      width: radius * 2,
      height: radius * 2,
      child: photoUrl == null || photoUrl!.isEmpty
          ? const CircleAvatar(child: Icon(Icons.person_outline))
          : Image.network(
              photoUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const CircleAvatar(child: Icon(Icons.person_outline)),
            ),
    ),
  );
}
