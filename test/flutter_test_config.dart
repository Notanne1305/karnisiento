import 'dart:async';

import 'package:flutter_dotenv/flutter_dotenv.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  dotenv.testLoad(
    fileInput: '''
FIREBASE_PROJECT_ID=test-project
FIREBASE_MESSAGING_SENDER_ID=000000000000
FIREBASE_STORAGE_BUCKET=test-project.firebasestorage.app
FIREBASE_AUTH_DOMAIN=test-project.firebaseapp.com
FIREBASE_WEB_MEASUREMENT_ID=G-TESTWEB000
FIREBASE_WINDOWS_MEASUREMENT_ID=G-TESTWIN000
FIREBASE_WEB_API_KEY=test-web-key
FIREBASE_WEB_APP_ID=1:000000000000:web:test
FIREBASE_ANDROID_API_KEY=test-android-key
FIREBASE_ANDROID_APP_ID=1:000000000000:android:test
FIREBASE_IOS_API_KEY=test-ios-key
FIREBASE_IOS_APP_ID=1:000000000000:ios:test
FIREBASE_MACOS_API_KEY=test-macos-key
FIREBASE_MACOS_APP_ID=1:000000000000:macos:test
FIREBASE_WINDOWS_API_KEY=test-windows-key
FIREBASE_WINDOWS_APP_ID=1:000000000000:windows:test
FIREBASE_IOS_BUNDLE_ID=com.example.test
CLOUDINARY_CLOUD_NAME=test-cloud
CLOUDINARY_UPLOAD_PRESET=test-preset
''',
  );
  await testMain();
}
