import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:karnisiento/config/config_error_app.dart';
import 'package:karnisiento/config/env.dart';
import 'package:karnisiento/firebase_options.dart';
import 'package:karnisiento/screens/auth/login_screen.dart';
import 'package:karnisiento/screens/home/home_screen.dart';
import 'package:karnisiento/services/auth_service.dart';
import 'package:karnisiento/services/cloudinary_service.dart';
import 'package:karnisiento/services/dashboard_provider.dart';
import 'package:karnisiento/services/dashboard_service.dart';
import 'package:karnisiento/services/firestore_paths.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/services/live_pig_draft_provider.dart';
import 'package:karnisiento/services/sales_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_constants.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/debt_reminder.dart';
import 'package:provider/provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final envResult = await Env.load();
  if (envResult.hasErrors) {
    runApp(
      ConfigErrorApp(
        missingKeys: envResult.missingKeys,
        loadError: envResult.loadError,
      ),
    );
    return;
  }

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  runApp(const KarniSientoApp());
}

class KarniSientoApp extends StatelessWidget {
  const KarniSientoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthService>(create: (_) => AuthService()),
        Provider<CloudinaryService>(create: (_) => CloudinaryService()),
      ],
      child: const _AuthRouter(),
    );
  }
}

class _AuthRouter extends StatefulWidget {
  const _AuthRouter();

  @override
  State<_AuthRouter> createState() => _AuthRouterState();
}

class _AuthRouterState extends State<_AuthRouter> {
  late final Stream<User?> _authChanges;

  @override
  void initState() {
    super.initState();
    _authChanges = context.read<AuthService>().authStateChanges;
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: _authChanges,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Scaffold(
          backgroundColor: AppColors.background,
          body: Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
        );
      }

      if (snapshot.hasError) {
        return MaterialApp(
          title: AppConstants.appName,
          theme: buildAppTheme(),
          home: Scaffold(
            body: Center(
              child: Text('Could not check sign-in status: ${snapshot.error}'),
            ),
          ),
        );
      }
      final user = snapshot.data;
      if (user == null) {
        return MaterialApp(
          key: const ValueKey('signed-out'),
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          home: const LoginScreen(),
          onGenerateRoute: AppRoutes.onGenerateRoute,
        );
      }
      return _AuthenticatedApp(key: ValueKey(user.uid), user: user);
    },
  );
}

class _AuthenticatedApp extends StatelessWidget {
  const _AuthenticatedApp({required this.user, super.key});

  final User user;

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: ValueKey(user.uid),
    child: MultiProvider(
      providers: [
        Provider<FirestorePaths>(create: (_) => FirestorePaths()),
        Provider<InventoryService>(
          create: (context) =>
              InventoryService(paths: context.read<FirestorePaths>()),
        ),
        Provider<SalesService>(
          create: (context) =>
              SalesService(paths: context.read<FirestorePaths>()),
        ),
        Provider<DashboardService>(
          create: (context) =>
              DashboardService(paths: context.read<FirestorePaths>()),
        ),
        ChangeNotifierProvider<LivePigDraftProvider>(
          create: (context) => LivePigDraftProvider(
            inventoryService: context.read<InventoryService>(),
            cloudinaryService: context.read<CloudinaryService>(),
          ),
        ),
        ChangeNotifierProvider<DashboardProvider>(
          create: (context) =>
              DashboardProvider(context.read<DashboardService>()),
        ),
      ],
      child: MaterialApp(
        key: ValueKey('authenticated-${user.uid}'),
        navigatorKey: appNavigatorKey,
        builder: (context, child) =>
            DebtReminder(child: child ?? const SizedBox.shrink()),
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: _ProfileStartup(user: user),
        onGenerateRoute: AppRoutes.onGenerateRoute,
      ),
    ),
  );
}

class _ProfileStartup extends StatefulWidget {
  const _ProfileStartup({required this.user});

  final User user;

  @override
  State<_ProfileStartup> createState() => _ProfileStartupState();
}

class _ProfileStartupState extends State<_ProfileStartup> {
  late Future<void> _profileFuture;

  @override
  void initState() {
    super.initState();
    _profileFuture = _ensureProfile();
  }

  Future<void> _ensureProfile() =>
      context.read<AuthService>().ensureUserProfile(user: widget.user);

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _profileFuture,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Could not initialize account: ${snapshot.error}'),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: () =>
                        setState(() => _profileFuture = _ensureProfile()),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(
          backgroundColor: AppColors.background,
          body: Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
        );
      }
      return const HomeScreen();
    },
  );
}
