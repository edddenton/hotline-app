import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

import '../reader/original_image.dart';
import 'image_viewer_page.dart';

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
  StreamSubscription<dynamic>? _windowsMessages;
  String? _error;
  bool _ready = false;
  bool _openingOriginal = false;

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
        await controller.addScriptToExecuteOnDocumentCreated(
          hotlineOriginalImageBridge,
        );
        _windowsMessages = controller.webMessage.listen(_onBridgeMessage);
        await controller.loadUrl(Uri.file(widget.file.path).toString());
        if (!mounted) {
          await _windowsMessages?.cancel();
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
      await controller.addJavaScriptChannel(
        'HotlineOriginal',
        onMessageReceived: (message) => _onBridgeMessage(message.message),
      );
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            controller.runJavaScript(hotlineOriginalImageBridge);
          },
          onNavigationRequest: (request) {
            if (_isOriginalImageNavigation(request.url)) {
              _onBridgeMessage(request.url);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      );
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

  bool _isOriginalImageNavigation(String url) {
    return url.startsWith('data:image') || url.startsWith('blob:');
  }

  void _onBridgeMessage(Object? message) {
    final src = originalImageSourceFromMessage(message);
    if (src == null) {
      return;
    }
    unawaited(_openOriginal(src));
  }

  Future<void> _openOriginal(String src) async {
    if (_openingOriginal) {
      return;
    }
    _openingOriginal = true;
    try {
      final bytes = await loadOriginalImage(src, issueFile: widget.file);
      if (!mounted) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ImageViewerPage(
            bytes: bytes,
            title: 'Original image',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the original image.')),
      );
    } finally {
      _openingOriginal = false;
    }
  }

  @override
  void dispose() {
    _windowsMessages?.cancel();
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
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            )
          : !_ready
          ? const Center(child: CircularProgressIndicator())
          : Platform.isWindows
          ? Webview(_windowsController!)
          : WebViewWidget(controller: _androidController!),
    );
  }
}
