import 'dart:io';


import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

import 'app_version.dart';
import 'dart:async';

import 'library/library_service.dart';
import 'likes/likes_controller.dart';
import 'splash/splash_store.dart';
import 'mega/mega_client.dart';
import 'mega/mega_models.dart';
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
  late final LikesController _likes;
  late final SplashStore _splash;
  SplashState? _splashState;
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
    _likes = LikesController(
      client: _client,
      directory: Directory('${support.path}/hotline-likes'),
    );
    _splash = SplashStore(
      client: _client,
      directory: Directory('${support.path}/hotline-splash'),
    );
    _splashState = await _splash.loadLocal();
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
    } catch (error) {
      if (isDefinitiveAuthRejection(error)) {
        await _client.discardSession();
        bootError = 'Saved sign-in could not be restored. Sign in again.';
      } else if (await _client.hasSavedSession()) {
        resumed = true;
      } else {
        bootError = 'Saved sign-in could not be restored. Sign in again.';
      }
    }
    if (resumed) {
      await _prepareSplashForLaunch();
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

  Future<void> _prepareSplashForLaunch() async {
    try {
      await _splash.refreshFromMega();
    } catch (_) {}
    var state = await _splash.loadLocal();
    final pointer = state.pointer;
    if (state.image == null && pointer != null) {
      await _cacheSplashFromLibrary(pointer);
      state = await _splash.loadLocal();
    }
    _splashState = state;
    if (state.image != null) {
      await Future<void>.delayed(const Duration(milliseconds: 900));
    }
  }

  Future<void> _cacheSplashFromLibrary(SplashPointer pointer) async {
    try {
      final snapshot = await _library.load();
      for (final issue in snapshot.issues) {
        if (issue.year != pointer.year || issue.baseName != pointer.issue) {
          continue;
        }
        if (!await _library.isIssueCached(issue)) {
          return;
        }
        final file = await _library.openIssue(issue);
        await _splash.cacheFromIssue(pointer, file);
        return;
      }
    } catch (_) {}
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
                  Expanded(
                    child: _splashState?.image == null
                        ? const Center(child: CircularProgressIndicator())
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.file(_splashState!.image!, fit: BoxFit.cover),
                              Align(
                                alignment: Alignment.bottomCenter,
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    _splashState!.title,
                                    style: const TextStyle(fontSize: 28),
                                  ),
                                ),
                              ),
                            ],
                          ),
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
              likes: _likes,
              splash: _splash,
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
