import 'dart:io';


import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

import 'app_version.dart';
import 'library/library_service.dart';
import 'mega/mega_client.dart';
import 'settings/app_settings.dart';
import 'ui/diagnostics.dart';
import 'ui/library_page.dart';
import 'ui/login_page.dart';
import 'updates/update_checker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    final support = await getApplicationSupportDirectory();
    await WebviewController.initializeEnvironment(
      userDataPath: '${support.path}\\hotline-webview2',
      additionalArguments: '--allow-file-access-from-files',
    );
  }
  runApp(const HotlineApp());
}

class HotlineApp extends StatefulWidget {
  const HotlineApp({super.key});

  @override
  State<HotlineApp> createState() => _HotlineAppState();
}

class _HotlineAppState extends State<HotlineApp> {
  final _client = MegaClient();
  late final LibraryService _library;
  late final UpdateChecker _updates;
  bool _servicesReady = false;
  bool _booting = true;
  bool _signedIn = false;
  String? _bootError;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _prepareServices() async {
    if (_servicesReady) {
      return;
    }
    final support = await getApplicationSupportDirectory();
    _library = LibraryService(
      client: _client,
      settingsStore: SettingsStore(File('${support.path}/hotline-settings.json')),
    );
    _updates = UpdateChecker(currentVersion: HotlineVersion.versionName);
    _servicesReady = true;
  }

  Future<void> _restore() async {
    await _prepareServices();
    var resumed = false;
    String? bootError;
    try {
      final hadSession = await _client.hasSavedSession();
      resumed = await _client.resumeSession();
      if (hadSession && !resumed) {
        bootError = 'Saved sign-in could not be restored. Sign in again.';
      }
    } catch (_) {
      await _client.discardSession();
      bootError = 'Saved sign-in could not be restored. Sign in again.';
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _signedIn = resumed;
      _bootError = bootError;
      _booting = false;
    });
  }

  Future<void> _signOut() async {
    await _client.logout();
    await _library.clearLocalData();
    if (!mounted) {
      return;
    }
    setState(() => _signedIn = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hotline',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFC9A227),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF101010),
        useMaterial3: true,
      ),
      home: _booting
          ? Scaffold(
              body: Column(
                children: [
                  const Expanded(
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: VersionLabel(client: _client),
                  ),
                ],
              ),
            )
          : _signedIn
          ? LibraryPage(
              library: _library,
              updateChecker: _updates,
              onSignOut: _signOut,
            )
          : LoginPage(
              client: _client,
              bootError: _bootError,
              onSignedIn: () => setState(() {
                _signedIn = true;
                _bootError = null;
              }),
            ),
    );
  }
}
