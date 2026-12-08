
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:soochi/authentication/signup_page.dart';
import 'package:soochi/models/user.dart';
import 'package:soochi/utils/cached_data.dart';
import 'package:soochi/views/admin_home_page.dart';
import 'package:soochi/views/on_duty_page.dart';

import 'firebase_options.dart';
import 'package:soochi/version.dart';

Future<void> main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();

  FlutterNativeSplash.preserve(
    widgetsBinding: widgetsBinding,
  );

  try {
    // STEP 1: Initialize Firebase
    debugPrint('STEP 1: Starting Firebase');

    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    debugPrint('STEP 2: Firebase initialized');

    // STEP 2: Enable Firestore persistence
    FirebaseFirestore.instance.settings =
        const Settings(persistenceEnabled: true);

    // STEP 3: Load environment variables
    debugPrint('STEP 3: Loading ENV');

    await dotenv.load(fileName: '.env');

    debugPrint('STEP 4: ENV loaded');

    // STEP 4: Initialize Remote Config
    debugPrint('STEP 5: Starting Remote Config');

    final remoteConfig = FirebaseRemoteConfig.instance;

    await remoteConfig.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 10),
        minimumFetchInterval: Duration.zero,
      ),
    );

    // If Remote Config cannot be reached, use the current
    // application version as the default allowed version.
    await remoteConfig.setDefaults({
      'versions': version,
    });

    try {
      await remoteConfig.fetchAndActivate();
      debugPrint('STEP 6: Remote Config loaded');
    } catch (e) {
      debugPrint('Remote Config unavailable: $e');
      debugPrint('Continuing with default version configuration.');
    }

    // STEP 5: Check application version
    final allowedVersions = remoteConfig
        .getString('versions')
        .split(';')
        .map((v) => v.trim())
        .where((v) => v.isNotEmpty)
        .toList();

    debugPrint('Current version: $version');
    debugPrint('Allowed versions: $allowedVersions');

    if (allowedVersions.isNotEmpty &&
        !allowedVersions.contains(version)) {
      debugPrint('Version mismatch: Upgrade required');

      FlutterNativeSplash.remove();

      runApp(UpgradeAppPage(version));
      return;
    }

    // STEP 6: Load cached user information
    debugPrint('STEP 7: Loading cached user data');

    final cachedData =
        await CachedData.getCachedNameRoleAndArea();

    debugPrint('STEP 8: Cached data loaded: $cachedData');

    // STEP 7: Start application
    FlutterNativeSplash.remove();

    runApp(
      MyApp(
        userRole: cachedData.$2,
      ),
    );

    debugPrint('STEP 9: MyApp started');
  } catch (e, stackTrace) {
    debugPrint('STARTUP ERROR: $e');
    debugPrint(stackTrace.toString());

    FlutterNativeSplash.remove();

    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: Colors.orange.shade50,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'SmartClean Startup Error\n\n$e',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  color: Colors.red,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------
// UPGRADE REQUIRED PAGE
// --------------------------------------------------

class UpgradeAppPage extends StatelessWidget {
  final String currentVersion;

  const UpgradeAppPage(
    this.currentVersion, {
    super.key,
  });

  Future<void> _downloadLatestVersion() async {
    final remoteConfig = FirebaseRemoteConfig.instance;

    final allowedVersions = remoteConfig
        .getString('versions')
        .split(';')
        .map((v) => v.trim())
        .where((v) => v.isNotEmpty)
        .toList();

    if (allowedVersions.isEmpty) return;

    final latestVersion = allowedVersions.last;

    final url =
        'https://github.com/imhemish/smartclean/releases/download/'
        '$latestVersion/app-release.apk';

    final uri = Uri.parse(url);

    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );

    if (!launched) {
      debugPrint('Could not launch download URL: $url');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.download,
                  size: 100,
                  color: Colors.orange[800],
                ),
                const SizedBox(height: 20),
                Text(
                  'Upgrade Required',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange[800],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Current version: $currentVersion',
                  style: TextStyle(
                    fontSize: 18,
                    color: Colors.orange[800],
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _downloadLatestVersion,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange[700],
                  ),
                  child: const Text(
                    'Download Latest Version',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------
// MAIN APPLICATION
// --------------------------------------------------

class MyApp extends StatefulWidget {
  final UserRole? userRole;

  const MyApp({
    super.key,
    required this.userRole,
  });

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final Widget homePage;

  @override
  void initState() {
    super.initState();

    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      homePage = SignUpPage();
    } else if (widget.userRole == UserRole.Coordinator) {
      homePage = AdminHomePage();
    } else if (widget.userRole == UserRole.Supervisor) {
      homePage = OnDutyPage();
    } else {
      homePage = SignUpPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SmartClean',
      theme: ThemeData(
        scaffoldBackgroundColor: Colors.orange[50],
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.orange,
        ),
        appBarTheme: AppBarTheme(
          centerTitle: true,
          backgroundColor: Colors.orange[800],
          elevation: 0,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              bottom: Radius.circular(16),
            ),
          ),
          titleTextStyle: const TextStyle(
            letterSpacing: 2,
            fontSize: 23,
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        floatingActionButtonTheme:
            FloatingActionButtonThemeData(
          backgroundColor: Colors.orange[700],
        ),
      ),
      home: homePage,
    );
  }
}
