import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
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
  StreamSubscription<HistoryChanged>? _windowsHistory;
  StreamSubscription<String>? _windowsUrls;
  String? _error;
  bool _ready = false;
  bool _openingOriginal = false;
  bool _windowsCanGoBack = false;

  String get _issueUrl => Uri.file(widget.file.path).toString();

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
        _windowsHistory = controller.historyChanged.listen((history) {
          _windowsCanGoBack = history.canGoBack;
        });
        _windowsUrls = controller.url.listen(_onPossibleImageNavigation);
        _windowsController = controller;
        await controller.loadUrl(_issueUrl);
        if (!mounted) {
          await _windowsMessages?.cancel();
          await _windowsHistory?.cancel();
          await _windowsUrls?.cancel();
          await controller.dispose();
          return;
        }
        setState(() {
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
          onPageStarted: (_) {
            controller.runJavaScript(hotlineOriginalImageBridge);
          },
          onPageFinished: (_) {
            controller.runJavaScript(hotlineOriginalImageBridge);
          },
          onNavigationRequest: (request) {
            if (isOriginalImageNavigation(request.url, issueUrl: _issueUrl)) {
              _onBridgeMessage(request.url);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onUrlChange: (change) {
            final url = change.url;
            if (url != null) {
              _onPossibleImageNavigation(url);
            }
          },
        ),
      );
      if (controller.platform is AndroidWebViewController) {
        final android = controller.platform as AndroidWebViewController;
        await android.setMediaPlaybackRequiresUserGesture(false);
      }
      _androidController = controller;
      await controller.loadFile(widget.file.path);
      await controller.enableZoom(true);
      if (!mounted) {
        return;
      }
      setState(() {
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

  void _onPossibleImageNavigation(String url) {
    if (!isOriginalImageNavigation(url, issueUrl: _issueUrl)) {
      return;
    }
    unawaited(_recoverFromImageNavigation(url));
  }

  Future<void> _recoverFromImageNavigation(String url) async {
    if (Platform.isWindows) {
      if (_windowsCanGoBack) {
        await _windowsController?.goBack();
      }
    } else {
      final controller = _androidController;
      if (controller != null && await controller.canGoBack()) {
        await controller.goBack();
      }
    }
    _onBridgeMessage(url);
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

  Future<void> _handleBack() async {
    if (Platform.isWindows) {
      if (_windowsCanGoBack) {
        await _windowsController?.goBack();
        return;
      }
    } else {
      final controller = _androidController;
      if (controller != null && await controller.canGoBack()) {
        await controller.goBack();
        return;
      }
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _windowsMessages?.cancel();
    _windowsHistory?.cancel();
    _windowsUrls?.cancel();
    _windowsController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          unawaited(_handleBack());
        },
      },
      child: Focus(
        autofocus: true,
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              unawaited(_handleBack());
            }
          },
          child: Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              title: Text(widget.title),
              backgroundColor: Colors.black,
              leading: IconButton(
                tooltip: 'Back',
                onPressed: () => unawaited(_handleBack()),
                icon: const Icon(Icons.arrow_back),
              ),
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
          ),
        ),
      ),
    );
  }
}
