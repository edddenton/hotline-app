import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

import '../likes/last_call.dart';
import '../likes/likes_apply.dart';
import '../likes/likes_controller.dart';
import '../likes/likes_file.dart';
import '../likes/likes_open.dart';
import '../likes/tag_store.dart';
import '../reader/lightbox_layout.dart';
import '../reader/original_image.dart';
import '../reader/tag_tray.dart';
import '../splash/splash_store.dart';
import 'image_viewer_page.dart';

class ReaderPage extends StatefulWidget {
  const ReaderPage({
    super.key,
    required this.title,
    required this.file,
    required this.year,
    required this.issueName,
    required this.likes,
    required this.splash,
    required this.tags,
    this.lastCall = false,
  });

  final String title;
  final File file;
  final String year;
  final String issueName;
  final LikesController likes;
  final SplashStore splash;
  final TagStore tags;
  final bool lastCall;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> with WidgetsBindingObserver {
  WebViewController? _androidController;
  WebviewController? _windowsController;
  StreamSubscription<dynamic>? _windowsMessages;
  StreamSubscription<String>? _windowsUrls;
  String? _error;
  bool _ready = false;
  bool _openingOriginal = false;
  LikesFile? _likes;
  List<String> _shown = const [];
  Timer? _likesRefresh;

  String get _issueUrl => Uri.file(widget.file.path).toString();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _likesRefresh = Timer.periodic(const Duration(seconds: 45), (_) {
      unawaited(_refreshOpenLikes());
    });
    _open();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshOpenLikes());
    }
  }

  Future<void> _refreshOpenLikes() async {
    if (!mounted || !widget.likes.client.isLoggedIn) {
      return;
    }
    try {
      final likes = await widget.likes.load(
        year: widget.year,
        issue: widget.issueName,
        shown: _shown,
      );
      if (!mounted) {
        return;
      }
      _likes = likes;
      await _applyLikes(likes, shown: _shown);
    } catch (error) {
      debugPrint('Hotline likes refresh failed: $error');
    }
  }

  Future<void> _open() async {
    try {
      if (Platform.isWindows) {
        final controller = WebviewController();
        await controller.initialize();
        await controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
        await controller.setZoomControlEnabled(true);
        await controller.addScriptToExecuteOnDocumentCreated(
          '$hotlineOriginalImageBridge\n$hotlineLightboxLayoutPatch\n$hotlineTagTrayScript',
        );
        _windowsMessages = controller.webMessage.listen(_onHostMessage);
        _windowsUrls = controller.url.listen(_onPossibleImageNavigation);
        _windowsController = controller;
        await controller.loadUrl(_issueUrl);
        if (!mounted) {
          await _windowsMessages?.cancel();
          await _windowsUrls?.cancel();
          await controller.dispose();
          return;
        }
        setState(() {
          _ready = true;
        });
        unawaited(_pushTagCatalog());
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
      await controller.addJavaScriptChannel(
        'HotlineLikes',
        onMessageReceived: (message) => _onLikesMessage(message.message),
      );
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            controller.runJavaScript(hotlineOriginalImageBridge);
            controller.runJavaScript(hotlineLightboxLayoutPatch);
            controller.runJavaScript(hotlineTagTrayScript);
          },
          onPageFinished: (_) {
            controller.runJavaScript(hotlineOriginalImageBridge);
            controller.runJavaScript(hotlineLightboxLayoutPatch);
            controller.runJavaScript(hotlineTagTrayScript);
            unawaited(_pushTagCatalog());
            final likes = _likes;
            if (likes != null) {
              unawaited(_applyLikes(likes));
            }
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
      await _windowsController?.goBack();
    } else {
      final controller = _androidController;
      if (controller != null && await controller.canGoBack()) {
        await controller.goBack();
      }
    }
    _onBridgeMessage(url);
  }

  void _onHostMessage(Object? message) {
    if (_looksLikeLikesMessage(message)) {
      _onLikesMessage(message);
      return;
    }
    _onBridgeMessage(message);
  }

  bool _looksLikeLikesMessage(Object? message) {
    if (message is Map && message['type'] is String) {
      return true;
    }
    if (message is String && message.contains('"type"')) {
      return true;
    }
    return false;
  }

  void _onLikesMessage(Object? message) {
    unawaited(_handleLikesMessage(message));
  }

  Future<void> _handleLikesMessage(Object? message) async {
    Object? decoded = message;
    if (message is String) {
      try {
        decoded = jsonDecode(message);
      } catch (_) {
        return;
      }
    }
    if (decoded is! Map) {
      return;
    }
    final type = decoded['type'];
    final shown = <String>[];
    final rawShown = decoded['shown'];
    if (rawShown is List) {
      for (final item in rawShown) {
        if (item is String) {
          shown.add(item);
        }
      }
    }
    if (type == 'ready') {
      _shown = shown;
      final likes = await openIssueLikes(
        readLocal: () => widget.likes.readLocal(widget.year, widget.issueName),
        loadRemote: () async {
          await _waitForMega();
          return widget.likes.load(
            year: widget.year,
            issue: widget.issueName,
            shown: shown,
          );
        },
        apply: (likes) {
          _likes = likes;
          unawaited(_applyLikes(likes, shown: shown));
        },
        empty: LikesFile(
          issue: widget.issueName,
          year: widget.year,
          shown: shown,
          likes: {},
        ),
      );
      _likes = likes;
      if (await issueAllowsSplash(widget.file)) {
        _likes = await widget.likes.noteCallback(_likes ?? likes);
      }
      if (widget.lastCall ||
          await issueIsLastCall(
            widget.file,
            title: widget.title,
            fileName: widget.issueName,
          )) {
        _likes = await widget.likes.noteLastCall(_likes ?? likes);
      }
      if (!widget.likes.client.isLoggedIn) {
        unawaited(_reloadLikesWhenSignedIn(shown));
      }
      return;
    }
    if (type == 'tray') {
      widget.likes.client.diagnostics.add(
        'tray ${decoded['event'] ?? 'event'} issue=${widget.issueName} reason=${decoded['reason'] ?? ''} id=${decoded['id'] ?? ''} liked=${decoded['liked'] ?? ''} chips=${decoded['chips'] ?? ''}',
      );
      return;
    }
    if (type == 'tags' && decoded['id'] is String) {
      widget.likes.client.diagnostics.add(
        'tags message issue=${widget.issueName} id=${decoded['id']}',
      );
      final current =
          _likes ??
          await widget.likes.load(
            year: widget.year,
            issue: widget.issueName,
            shown: shown,
          );
      final updated = await widget.likes.setTags(
        current: current,
        photoId: decoded['id'] as String,
        tags: _choices(decoded['tags']),
        negatives: _choices(decoded['negatives']),
        ts:
            (decoded['ts'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
      _likes = updated;
      widget.likes.client.diagnostics.add(
        'tags saved issue=${widget.issueName} id=${decoded['id']}',
      );
      await _applyLikes(updated, shown: shown);
      return;
    }
    if (type == 'like' && decoded['id'] is String) {
      final current =
          _likes ??
          await widget.likes.load(
            year: widget.year,
            issue: widget.issueName,
            shown: shown,
          );
      final updated = await widget.likes.setLiked(
        current: current,
        photoId: decoded['id'] as String,
        liked: decoded['liked'] == true,
        ts:
            (decoded['ts'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
      _likes = updated;
      await _applyLikes(updated, shown: shown);
      return;
    }
    if (type == 'splash' && decoded['id'] is String) {
      try {
        if (!await issueAllowsSplash(widget.file)) {
          return;
        }
        await widget.splash.setSplash(
          year: widget.year,
          issue: widget.issueName,
          photoId: decoded['id'] as String,
          issueFile: widget.file,
        );
        final saved = await widget.splash.loadLocal();
        debugPrint(
          'Hotline splash saved locally: image=${saved.image != null}, pointer=${saved.pointer?.photoId}',
        );
      } catch (error) {
        debugPrint('Hotline splash was not saved: $error');
      }
    }
  }

  Future<void> _waitForMega() async {
    for (
      var attempt = 0;
      attempt < 160 && !widget.likes.client.isLoggedIn;
      attempt++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  Future<void> _reloadLikesWhenSignedIn(List<String> shown) async {
    await _waitForMega();
    if (!mounted || !widget.likes.client.isLoggedIn) {
      return;
    }
    final likes = await widget.likes.load(
      year: widget.year,
      issue: widget.issueName,
      shown: shown,
    );
    _likes = likes;
    await _applyLikes(likes, shown: shown);
  }

  Map<String, TagChoice> _choices(Object? raw) {
    final out = <String, TagChoice>{};
    if (raw is Map) {
      raw.forEach((key, value) {
        if (value is Map) {
          out[key.toString()] = TagChoice.fromJson(
            value.map((k, v) => MapEntry(k.toString(), v)),
          );
        }
      });
    }
    return out;
  }

  Future<void> _pushTagCatalog() async {
    final catalog = await widget.tags.loadCatalog();
    final inset = mounted ? MediaQuery.viewPaddingOf(context).bottom : 0;
    final script =
        'window.hotlineApplyTagCatalog&&window.hotlineApplyTagCatalog(${jsonEncode(catalog.toJson())});'
        'window.hotlineTagCatalog=${jsonEncode(catalog.toJson())};'
        'document.documentElement.style.setProperty("--hl-safe-bottom","${inset}px");';
    if (Platform.isWindows) {
      await _windowsController?.executeScript(script);
    } else {
      await _androidController?.runJavaScript(script);
    }
  }

  Future<void> _applyLikes(
    LikesFile likes, {
    List<String> shown = const [],
  }) async {
    final likedIds = likes.likes.entries
        .where((entry) => entry.value.liked)
        .map((entry) => entry.key)
        .toList();
    if (shown.isNotEmpty &&
        likedIds.isNotEmpty &&
        likedIds.every((id) => !shown.contains(id))) {
      debugPrint(
        'Hotline likes: ${likedIds.length} saved likes do not match this issue\'s photo IDs.',
      );
    }
    final liked = likes.likes.values.where((like) => like.liked).length;
    widget.likes.client.diagnostics.add(
      'likes apply issue=${widget.issueName} liked=$liked',
    );
    unawaited(_pushTagCatalog());
    final script = likesApplyScript(likes);
    if (Platform.isWindows) {
      await _windowsController?.executeScript(script);
    } else {
      await _androidController?.runJavaScript(script);
    }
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
          builder: (_) =>
              ImageViewerPage(bytes: bytes, title: 'Original image'),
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

  Future<void> _handleBack({bool fromEscape = false}) async {
    if (await _closeLightboxIfOpen(fromEscape: fromEscape)) {
      return;
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<bool> _closeLightboxIfOpen({required bool fromEscape}) async {
    final script = hotlineLightboxBackScript(fromEscape: fromEscape);
    try {
      final Object? result;
      if (Platform.isWindows) {
        result = await _windowsController?.executeScript(script);
      } else {
        result = await _androidController?.runJavaScriptReturningResult(script);
      }
      return lightboxBackHandled(result);
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _likesRefresh?.cancel();
    _windowsMessages?.cancel();
    _windowsUrls?.cancel();
    _windowsController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          unawaited(_handleBack(fromEscape: true));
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
              title: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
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
