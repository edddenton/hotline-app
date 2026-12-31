import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

import 'app_version.dart';
import 'library/library_service.dart';
import 'mega/mega_client.dart';
import 'ui/library_page.dart';
import 'ui/login_page.dart';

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
  late final LibraryService _library = LibraryService(client: _client);
  bool _booting = true;
  bool _signedIn = false;
  String? _bootError;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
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
          ? const Scaffold(
              body: Column(
                children: [
                  Expanded(child: Center(child: CircularProgressIndicator())),
                  Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: Text(
                      HotlineVersion.label,
                      style: TextStyle(color: Colors.white38, fontSize: 12),
                    ),
                  ),
                ],
              ),
            )
          : _signedIn
          ? LibraryPage(library: _library, onSignOut: _signOut)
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
