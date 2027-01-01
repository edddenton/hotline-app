import 'dart:io';


import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

import 'app_version.dart';
import 'dart:async';

import 'library/library_service.dart';
import 'likes/likes_controller.dart';
import 'likes/tag_store.dart';
import 'splash/splash_store.dart';
import 'mega/mega_client.dart';
import 'mega/mega_tree_cache.dart';
import 'mega/mega_models.dart';
import 'settings/app_settings.dart';
import 'ui/diagnostics.dart';
import 'theme/hiatus_text.dart';
import 'theme/hotline_logo.dart';
import 'theme/hotline_theme.dart';
import 'ui/splash_sync_status.dart';
import 'ui/library_page.dart';
import 'ui/login_page.dart';
import 'updates/update_checker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(HiatusFace.load());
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

class _HotlineAppState extends State<HotlineApp> with WidgetsBindingObserver {
  final _client = MegaClient();
  late final LibraryService _library;
  late final UpdateChecker _updates;
  late final LikesController _likes;
  late final TagStore _tags;
  late final SplashStore _splash;
  SplashState? _splashState;
  bool _servicesReady = false;
  bool _booting = true;
  bool _signedIn = false;
  bool _splashVisible = false;
  String _splashStatus = 'Syncing with Mega…';
  String? _bootError;
  bool _startupSyncDone = false;
  bool _syncInFlight = false;
  bool _resumeSync = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_servicesReady) {
        unawaited(_likes.flushPendingUploads());
      }
      return;
    }
    if (state != AppLifecycleState.resumed || !_signedIn || _startupSyncDone) {
      return;
    }
    if (_syncInFlight) {
      _resumeSync = true;
      return;
    }
    unawaited(_resumeInBackground());
  }

  Future<void> _prepareServices() async {
    if (_servicesReady) {
      return;
    }
    final support = await getApplicationSupportDirectory();
    _client.attachTreeCache(
      MegaTreeCache(Directory('${support.path}/hotline-tree')),
    );
    _library = LibraryService(
      client: _client,
      settingsStore: SettingsStore(File('${support.path}/hotline-settings.json')),
    );
    _updates = UpdateChecker(currentVersion: HotlineVersion.versionName);
    _likes = LikesController(
      client: _client,
      directory: Directory('${support.path}/hotline-likes'),
    );
    _tags = TagStore(
      client: _client,
      directory: Directory('${support.path}/hotline-tags'),
    );
    _splash = SplashStore(
      client: _client,
      directory: Directory('${support.path}/hotline-splash'),
    );
    final splashWatch = Stopwatch()..start();
    _splashState = await _splash.loadLocal();
    debugPrint(
      'Hotline startup: local splash ${splashWatch.elapsedMilliseconds} ms, image=${_splashState?.image != null}, pointer=${_splashState?.pointer != null}',
    );
    _servicesReady = true;
  }

  Future<void> _restore() async {
    final started = Stopwatch()..start();
    await _prepareServices();
    if (!mounted) {
      return;
    }
    final hadSession = await _client.hasSavedSession();
    if (hadSession) {
      setState(() {
        _signedIn = true;
        _booting = false;
        _splashVisible = _splashState?.image != null;
      });
      debugPrint('Hotline startup: cached library shown in ${started.elapsedMilliseconds} ms');
      if (_splashVisible) {
        unawaited(_holdSplashUntilStartupSync());
      } else {
        unawaited(_resumeInBackground());
      }
      return;
    }

    var resumed = false;
    String? bootError;
    try {
      resumed = await _client.resumeSession();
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
    if (!mounted) {
      return;
    }
    setState(() {
      _signedIn = resumed;
      _bootError = bootError;
      _booting = false;
    });
  }

  Future<void> _holdSplashUntilStartupSync() async {
    final cap = Future<void>.delayed(const Duration(seconds: 45));
    final sync = _resumeInBackground();
    await Future.any<void>([sync, cap]);
    if (mounted && _splashVisible) {
      setState(() => _splashVisible = false);
    }
  }

  Future<void> _resumeInBackground() async {
    if (_syncInFlight) {
      _resumeSync = true;
      return;
    }
    _syncInFlight = true;
    await _client.holdWakeLock();
    final watch = Stopwatch()..start();
    try {
      if (_splashVisible) {
        final online = await _client.canReachMega();
        debugPrint('Hotline startup: MEGA reachability ${watch.elapsedMilliseconds} ms, online=$online');
        if (!online) {
          if (mounted) {
            setState(() => _splashStatus = 'Offline, showing saved issues');
          }
          return;
        }
      }
      final resumed = await _client.resumeSession();
      debugPrint('Hotline startup: MEGA session restore ${watch.elapsedMilliseconds} ms, resumed=$resumed');
      if (!resumed) {
        await _signOut();
        return;
      }
      await _prepareSplashForLaunch();
    } catch (error) {
      debugPrint('Hotline startup: MEGA session restore failed after ${watch.elapsedMilliseconds} ms');
      if (isDefinitiveAuthRejection(error)) {
        await _signOut();
      } else if (mounted && _splashVisible) {
        setState(() => _splashStatus = 'Offline, showing saved issues');
      }
    } finally {
      await _client.releaseWakeLock();
      _syncInFlight = false;
      if (_resumeSync && !_startupSyncDone && _signedIn) {
        _resumeSync = false;
        unawaited(_resumeInBackground());
      }
    }
  }

  Future<void> _prepareSplashForLaunch() async {
    final watch = Stopwatch()..start();
    var syncOk = true;
    _setSplashStatus('Syncing with Mega…');
    try {
      await _splash.refreshFromMega();
    } catch (error) {
      syncOk = false;
      debugPrint('Hotline startup: settings sync failed: $error');
    }
    _setSplashStatus('Syncing likes…');
    try {
      await _likes.healDuplicates();
    } catch (error) {
      syncOk = false;
      debugPrint('Hotline startup: likes heal failed: $error');
    }
    unawaited(_rebuildTasteQuietly());
    if (syncOk) {
      _startupSyncDone = true;
    }
    var state = await _splash.loadLocal();
    final pointer = state.pointer;
    if (state.image == null && pointer != null) {
      await _cacheSplashFromLibrary(pointer);
      state = await _splash.loadLocal();
    }
    debugPrint('Hotline startup: splash sync ${watch.elapsedMilliseconds} ms, image=${state.image != null}');
    if (mounted) {
      setState(() => _splashState = state);
    }
  }

  Future<void> _rebuildTasteQuietly() async {
    try {
      final splash = await _splash.loadLocal();
      await _tags.rebuild(
        likesDirectory: _likes.directory,
        splashPhotoId: splash.pointer?.photoId,
      );
    } catch (error) {
      debugPrint('Hotline taste profile rebuild skipped: $error');
    }
  }

  void _setSplashStatus(String status) {
    if (mounted && _splashVisible) {
      setState(() => _splashStatus = status);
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
      theme: hotlineTheme(),
      home: _splashVisible && _splashState?.image != null
          ? Scaffold(
              body: Stack(
                fit: StackFit.expand,
                children: [
                  Image.file(_splashState!.image!, fit: BoxFit.cover),
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x99000000), Color(0x00000000)],
                        ),
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: EdgeInsets.only(top: 10, bottom: 48),
                          child: Align(
                            alignment: Alignment.topCenter,
                            heightFactor: 1,
                            child: HotlineLogo(height: 108),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SplashSyncStatus(status: _splashStatus),
                ],
              ),
            )
          : _booting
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
              tags: _tags,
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
