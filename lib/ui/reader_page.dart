import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

class ReaderPage extends StatefulWidget {
  const ReaderPage({
    super.key,
    required this.title,
    required this.file,
  });

  final String title;
  final File file;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  WebViewController? _androidController;
  WebviewController? _windowsController;
  String? _error;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      if (Platform.isWindows) {
        final controller = WebviewController();
        await controller.initialize();
        await controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
        await controller.setZoomControlEnabled(true);
        await controller.loadUrl(Uri.file(widget.file.path).toString());
        if (!mounted) {
          await controller.dispose();
          return;
        }
        setState(() {
          _windowsController = controller;
          _ready = true;
        });
        return;
      }

      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF111111))
        ..enableZoom(true);
      if (controller.platform is AndroidWebViewController) {
        final android = controller.platform as AndroidWebViewController;
        await android.setMediaPlaybackRequiresUserGesture(false);
      }
      await controller.loadFile(widget.file.path);
      await controller.enableZoom(true);
      if (!mounted) {
        return;
      }
      setState(() {
        _androidController = controller;
        _ready = true;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = 'Could not open the issue viewer. $error';
      });
    }
  }

  @override
  void dispose() {
    _windowsController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: Colors.black,
      ),
      body: _error != null
          ? Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_error!, textAlign: TextAlign.center),
            ))
          : !_ready
              ? const Center(child: CircularProgressIndicator())
              : Platform.isWindows
                  ? Webview(_windowsController!)
                  : WebViewWidget(controller: _androidController!),
    );
  }
}
