import 'package:flutter/material.dart';

/// Shown when the `.env` asset is missing or a required key is empty.
class ConfigErrorApp extends StatelessWidget {
  const ConfigErrorApp({required this.missingKeys, this.loadError, super.key});

  final List<String> missingKeys;
  final String? loadError;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Configuration error',
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Colors.redAccent,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Configuration error',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (loadError != null) ...[
                      Text(loadError!),
                      const SizedBox(height: 12),
                    ],
                    if (missingKeys.isNotEmpty) ...[
                      const Text('Missing or empty .env values:'),
                      const SizedBox(height: 8),
                      ...missingKeys.map(
                        (key) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text('• $key'),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    const Text(
                      'Create a .env file from .env.example, fill in the '
                      'missing values, then restart the app.',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
