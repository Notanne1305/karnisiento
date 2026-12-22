import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:karnisiento/config/env.dart';

class CloudinaryService {
  CloudinaryService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<({String url, String publicId})> uploadPigPhoto(XFile image) =>
      _uploadImage(image);

  Future<({String url, String publicId})> uploadInventoryPhoto(XFile image) =>
      _uploadImage(image);

  Future<({String url, String publicId})> uploadPaymentPhoto(XFile image) =>
      _uploadImage(image);

  Future<({String url, String publicId})> uploadCustomerPhoto(XFile image) =>
      _uploadImage(image);

  /// Uploads a part (product) picture to Cloudinary.
  Future<({String url, String publicId})> uploadPartPhoto(XFile image) =>
      _uploadImage(image);

  Future<({String url, String publicId})> _uploadImage(XFile image) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('A signed-in user is required to upload images.');
    }
    final cloudName = Env.cloudinaryCloudName;
    final uploadPreset = Env.cloudinaryUploadPreset;
    if (cloudName.isEmpty || uploadPreset.isEmpty) {
      throw StateError('Cloudinary upload is not configured.');
    }

    final request =
        http.MultipartRequest(
            'POST',
            Uri.https('api.cloudinary.com', '/v1_1/$cloudName/image/upload'),
          )
          ..fields['upload_preset'] = uploadPreset
          ..files.add(
            http.MultipartFile.fromBytes(
              'file',
              await image.readAsBytes(),
              filename: image.name,
            ),
          );

    final response = await _client.send(request);
    final body = await response.stream.bytesToString();
    final decoded = jsonDecode(body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = decoded is Map<String, dynamic> ? decoded['error'] : null;
      final message =
          error is Map<String, dynamic> && error['message'] is String
          ? error['message'] as String
          : null;
      throw StateError(message ?? 'Cloudinary upload failed.');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['secure_url'] is! String ||
        decoded['public_id'] is! String) {
      throw const FormatException('Cloudinary returned an invalid response.');
    }
    return (
      url: decoded['secure_url'] as String,
      publicId: decoded['public_id'] as String,
    );
  }
}
