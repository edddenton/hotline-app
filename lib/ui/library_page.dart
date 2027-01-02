import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../library/issue_matcher.dart';
import '../library/library_service.dart';
import '../likes/likes_controller.dart';
import '../likes/tag_store.dart';
import '../splash/splash_store.dart';
import '../mega/mega_models.dart';
import '../updates/update_checker.dart';
import 'diagnostics.dart';
import 'reader_page.dart';
import 'settings_page.dart';
import '../theme/call_log_background.dart';
import '../theme/hiatus_text.dart';
import '../theme/hotline_logo.dart';
import '../theme/hotline_theme.dart';
import 'update_dialog.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    required this.library,
    required this.updateChecker,
    required this.likes,
    required this.splash,
    required this.tags,
    required this.onSignOut,
  });

  final LibraryService library;
  final UpdateChecker updateChecker;
  final LikesController likes;
  final SplashStore splash;
  final TagStore tags;
  final Future<void> Function() onSignOut;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  LibrarySnapshot? _snapshot;
  String? _error;
  bool _loading = true;
  bool _syncing = false;
  bool _sessionExpired = false;
  MagazineIssue? _opening;
  double? _progress;
  AppRelease? _availableUpdate;
  Timer? _offlineRetry;

  @override
  void initState() {
    super.initState();
    unawaited(_showCachedThenSync());
    _checkForUpdates(manual: false);
  }

  Future<void> _showCachedThenSync() async {
    final cached = await widget.library.loadCached();
    if (cached != null && mounted) {
      setState(() {
        _snapshot = cached;
        _loading = false;
      });
    }
    for (var attempt = 0; attempt < 40 && !widget.library.client.isLoggedIn; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    await _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _syncing = _snapshot != null;
      _loading = _snapshot == null;
      _error = null;
    });
    try {
      final snapshot = await widget.library.load(refresh: true);
      if (!mounted) {
        return;
      }
      setState(() {
        _snapshot = snapshot;
        _loading = false;
        _syncing = false;
      });
      _scheduleOfflineRetry();
      unawaited(_followSplash(snapshot));
      return;
    } on MegaException catch (error) {
      if (!mounted) {
        return;
      }
      final expired = isDefinitiveAuthRejection(error);
      setState(() {
        _sessionExpired = expired;
        _error = expired || _snapshot != null ? null : error.message;
        _loading = false;
        _syncing = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = _snapshot == null ? 'Could not load the issue folder.' : null;
        _loading = false;
        _syncing = false;
      });
    }
  }

  Future<void> _checkForUpdates({required bool manual}) async {
    try {
      final settings = await widget.library.settings();
      final now = DateTime.now();
      if (!manual &&
          !shouldCheckForUpdates(
            lastCheckMs: settings.lastUpdateCheckMs,
            now: now,
          )) {
        return;
      }
      final release = await widget.updateChecker.latestNewerRelease();
      settings.lastUpdateCheckMs = now.millisecondsSinceEpoch;
      await widget.library.settingsStore.save(settings);
      if (!mounted) {
        return;
      }
      setState(() => _availableUpdate = release);
      if (release != null && manual) {
        await showUpdateDialog(
          context: context,
          release: release,
          checker: widget.updateChecker,
        );
      } else if (release == null && manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Hotline is up to date.')),
        );
      }
    } catch (_) {
      if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not check for updates.')),
        );
      }
    }
  }

  Future<void> _open(MagazineIssue issue) async {
    final cached = await widget.library.isIssueCached(issue);
    if (!mounted) {
      return;
    }
    if (!cached) {
      setState(() {
        _opening = issue;
        _progress = 0;
      });
    }
    try {
      final file = await widget.library.openIssue(
        issue,
        onProgress: (progress) {
          if (!mounted || cached) {
            return;
          }
          setState(() {
            _opening = issue;
            _progress = progress.fraction;
          });
        },
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _opening = null;
        _progress = null;
      });
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ReaderPage(
            title: issue.title,
            file: file,
            year: issue.year,
            issueName: issue.baseName,
            likes: widget.likes,
            splash: widget.splash,
            tags: widget.tags,
            lastCall: issue.lastCall,
            blindPick: issue.blindPick,
          ),
        ),
      );
      if (!mounted) {
        return;
      }
      await _refreshCachedState();
    } on MegaException catch (error) {
      if (mounted && isDefinitiveAuthRejection(error)) {
        setState(() => _sessionExpired = true);
      } else if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not download this issue.')),
        );
      }
    } finally {
      if (mounted && _opening != null) {
        setState(() {
          _opening = null;
          _progress = null;
        });
      }
    }
  }

  Future<void> _followSplash(LibrarySnapshot snapshot) async {
    try {
      final state = await widget.splash.loadLocal();
      final pointer = state.pointer;
      if (pointer == null || state.image != null) {
        return;
      }
      for (final issue in snapshot.issues) {
        if (issue.year == pointer.year && issue.baseName == pointer.issue) {
          final file = await widget.library.openIssue(issue);
          await widget.splash.cacheFromIssue(pointer, file);
          return;
        }
      }
    } catch (_) {}
  }

  void _scheduleOfflineRetry() {
    _offlineRetry?.cancel();
    if (_snapshot?.offline != true) {
      return;
    }
    _offlineRetry = Timer(const Duration(seconds: 10), () async {
      if (!mounted || _snapshot?.offline != true) {
        return;
      }
      try {
        final snapshot = await widget.library.load(refresh: true);
        if (!mounted) {
          return;
        }
        setState(() => _snapshot = snapshot);
      } catch (_) {}
      if (mounted && _snapshot?.offline == true) {
        _scheduleOfflineRetry();
      }
    });
  }

  @override
  void dispose() {
    _offlineRetry?.cancel();
    super.dispose();
  }

  Future<void> _refreshCachedState() async {
    try {
      final snapshot = await widget.library.load();
      if (!mounted) {
        return;
      }
      setState(() => _snapshot = snapshot);
    } catch (_) {}
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsPage(
          library: widget.library,
          onSignOut: widget.onSignOut,
          onCheckForUpdates: () => _checkForUpdates(manual: true),
          onClearSplash: widget.splash.clearSplash,
          onOpenDiagnostics: () => showMegaDiagnostics(context, widget.library.client),
          tags: widget.tags,
          likesDirectory: widget.likes.directory,
        ),
      ),
    );
    if (mounted) {
      await _refreshCachedState();
    }
  }

  @override
  Widget build(BuildContext context) {
    return CallLogBackground(
      child: Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: const HotlineLogo(height: 58),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: _openSettings,
            icon: const Icon(Icons.settings),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              if (_availableUpdate != null)
                MaterialBanner(
                  content: Text('Hotline ${_availableUpdate!.tag} is available.'),
                  actions: [
                    TextButton(
                      onPressed: () {
                        showUpdateDialog(
                          context: context,
                          release: _availableUpdate!,
                          checker: widget.updateChecker,
                        );
                      },
                      child: const Text('View'),
                    ),
                  ],
                ),
              if (_sessionExpired)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text('MEGA session expired. Sign in again. Likes stay on this device.'),
                      ),
                      TextButton(
                        onPressed: widget.onSignOut,
                        child: const Text('Sign in'),
                      ),
                    ],
                  ),
                ),
              if (_syncing)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('Syncing with MEGA…'),
                ),
              if (_snapshot?.offline == true)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('Showing the saved library. You are offline.'),
                ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _reload,
                  child: _buildBody(),
                ),
              ),
            ],
          ),
          if (_opening != null)
            ColoredBox(
              color: Colors.black54,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Downloading ${_opening!.title}'),
                          const SizedBox(height: 16),
                          LinearProgressIndicator(value: _progress),
                          const SizedBox(height: 8),
                          Text(
                            '${((_progress ?? 0) * 100).toStringAsFixed(0)}%',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
    );
  }

  Widget _buildBody() {
    if (_loading && _snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
          Center(
            child: FilledButton(
              onPressed: () async {
                await widget.onSignOut();
              },
              child: const Text('Back to login'),
            ),
          ),
          Center(
            child: CopyDiagnosticsButton(client: widget.library.client),
          ),
        ],
      );
    }
    final snapshot = _snapshot;
    if (snapshot == null || snapshot.issues.isEmpty) {
      return ListView(
        children: const [
          Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No issues found in /Hotline/issues/.',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }

    return CustomScrollView(
      slivers: [
        for (final year in snapshot.years) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: HiatusText(
                  year.isEmpty ? 'Issues' : year,
                  height: 26,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 280,
                childAspectRatio: 0.72,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final issues = snapshot.issues
                      .where((issue) => issue.year == year)
                      .toList();
                  return _issueTile(snapshot, issues[index]);
                },
                childCount: snapshot.issues
                    .where((issue) => issue.year == year)
                    .length,
              ),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }

  Widget _issueTile(LibrarySnapshot snapshot, MagazineIssue issue) {
    final cover = snapshot.covers[widget.library.coverKey(issue)];
    final cached = snapshot.cachedHandles.contains(issue.issue.handle);
    return InkWell(
      onTap: _opening == null ? () => _open(issue) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: HotlineColors.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0x99FF2E93)),
              ),
              child: cover == null
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.menu_book, size: 48),
                          SizedBox(height: 8),
                          Text('No cover'),
                        ],
                      ),
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(cover, fit: BoxFit.cover),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Text(issue.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          Text(
            _dateLabel(issue.sortDate),
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          if (cached)
            const Text(
              'Cached',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
        ],
      ),
    );
  }

  String _dateLabel(DateTime date) {
    if (date.millisecondsSinceEpoch == 0) {
      return '';
    }
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}
