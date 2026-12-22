import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Result of loading and validating the local `.env` configuration.
class EnvConfigResult {
  const EnvConfigResult.ok()
    : missingKeys = const <String>[],
      loadError = null;

  const EnvConfigResult.error(this.missingKeys, {this.loadError});

  final List<String> missingKeys;
  final String? loadError;

  bool get hasErrors => loadError != null || missingKeys.isNotEmpty;
}

/// Typed access to configuration loaded from the `.env` asset.
class Env {
  Env._();

  static const String _projectIdKey = 'FIREBASE_PROJECT_ID';
  static const String _senderIdKey = 'FIREBASE_MESSAGING_SENDER_ID';
  static const String _storageBucketKey = 'FIREBASE_STORAGE_BUCKET';
  static const String _authDomainKey = 'FIREBASE_AUTH_DOMAIN';
  static const String _webMeasurementIdKey = 'FIREBASE_WEB_MEASUREMENT_ID';
  static const String _windowsMeasurementIdKey =
      'FIREBASE_WINDOWS_MEASUREMENT_ID';
  static const String _webApiKey = 'FIREBASE_WEB_API_KEY';
  static const String _androidApiKey = 'FIREBASE_ANDROID_API_KEY';
  static const String _iosApiKey = 'FIREBASE_IOS_API_KEY';
  static const String _macosApiKey = 'FIREBASE_MACOS_API_KEY';
  static const String _windowsApiKey = 'FIREBASE_WINDOWS_API_KEY';
  static const String _webAppId = 'FIREBASE_WEB_APP_ID';
  static const String _androidAppId = 'FIREBASE_ANDROID_APP_ID';
  static const String _iosAppId = 'FIREBASE_IOS_APP_ID';
  static const String _macosAppId = 'FIREBASE_MACOS_APP_ID';
  static const String _windowsAppId = 'FIREBASE_WINDOWS_APP_ID';
  static const String _iosBundleIdKey = 'FIREBASE_IOS_BUNDLE_ID';
  static const String _cloudinaryCloudNameKey = 'CLOUDINARY_CLOUD_NAME';
  static const String _cloudinaryUploadPresetKey =
      'CLOUDINARY_UPLOAD_PRESET';

  /// Loads `.env` and validates the keys required for the current platform.
  static Future<EnvConfigResult> load() async {
    try {
      await dotenv.load(fileName: '.env');
    } catch (error) {
      return EnvConfigResult.error(
        requiredKeysForCurrentPlatform(),
        loadError: 'Could not load the .env asset: $error',
      );
    }

    final missing = requiredKeysForCurrentPlatform()
        .where((key) => (dotenv.env[key] ?? '').trim().isEmpty)
        .toList();
    if (missing.isNotEmpty) {
      return EnvConfigResult.error(missing);
    }
    return const EnvConfigResult.ok();
  }

  /// Keys that must be non-empty for the current platform plus Cloudinary.
  static List<String> requiredKeysForCurrentPlatform() {
    const shared = [
      _projectIdKey,
      _senderIdKey,
      _storageBucketKey,
      _cloudinaryCloudNameKey,
      _cloudinaryUploadPresetKey,
    ];

    if (kIsWeb) {
      return [
        ...shared,
        _authDomainKey,
        _webMeasurementIdKey,
        _webApiKey,
        _webAppId,
      ];
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return [...shared, _androidApiKey, _androidAppId];
      case TargetPlatform.iOS:
        return [...shared, _iosApiKey, _iosAppId, _iosBundleIdKey];
      case TargetPlatform.macOS:
        return [...shared, _macosApiKey, _macosAppId, _iosBundleIdKey];
      case TargetPlatform.windows:
        return [
          ...shared,
          _authDomainKey,
          _windowsMeasurementIdKey,
          _windowsApiKey,
          _windowsAppId,
        ];
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        return shared;
    }
  }

  static String _require(String key) {
    final value = (dotenv.env[key] ?? '').trim();
    if (value.isEmpty) {
      throw StateError('Missing environment value: $key');
    }
    return value;
  }

  static String get firebaseProjectId => _require(_projectIdKey);
  static String get firebaseMessagingSenderId => _require(_senderIdKey);
  static String get firebaseStorageBucket => _require(_storageBucketKey);
  static String get firebaseAuthDomain => _require(_authDomainKey);

  static String get firebaseWebMeasurementId =>
      _require(_webMeasurementIdKey);
  static String get firebaseWindowsMeasurementId =>
      _require(_windowsMeasurementIdKey);

  static String get firebaseWebApiKey => _require(_webApiKey);
  static String get firebaseAndroidApiKey => _require(_androidApiKey);
  static String get firebaseIosApiKey => _require(_iosApiKey);
  static String get firebaseMacosApiKey => _require(_macosApiKey);
  static String get firebaseWindowsApiKey => _require(_windowsApiKey);

  static String get firebaseWebAppId => _require(_webAppId);
  static String get firebaseAndroidAppId => _require(_androidAppId);
  static String get firebaseIosAppId => _require(_iosAppId);
  static String get firebaseMacosAppId => _require(_macosAppId);
  static String get firebaseWindowsAppId => _require(_windowsAppId);

  static String get firebaseIosBundleId => _require(_iosBundleIdKey);

  static String get cloudinaryCloudName => _require(_cloudinaryCloudNameKey);
  static String get cloudinaryUploadPreset =>
      _require(_cloudinaryUploadPresetKey);
}
