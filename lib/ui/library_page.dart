import 'package:material_ui/material_ui.dart';

import '../library/issue_matcher.dart';
import '../library/library_service.dart';
import '../mega/mega_models.dart';
import 'diagnostics.dart';
import 'reader_page.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    required this.library,
    required this.onSignOut,
  });

  final LibraryService library;
  final Future<void> Function() onSignOut;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  LibrarySnapshot? _snapshot;
  String? _error;
  bool _loading = true;
  MagazineIssue? _opening;
  double? _progress;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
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
      });
    } on MegaException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = 'Could not load the issue folder.';
        _loading = false;
      });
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
      // Drop the overlay before the reader covers the grid. Leaving it up
      // until this method returns keeps a 100% download card over the grid
      // after the reader is closed, while the library refresh is still running.
      setState(() {
        _opening = null;
        _progress = null;
      });
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ReaderPage(title: issue.title, file: file),
        ),
      );
      if (!mounted) {
        return;
      }
      await _refreshCachedState();
    } on MegaException catch (error) {
      if (mounted) {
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

  Future<void> _refreshCachedState() async {
    try {
      final snapshot = await widget.library.load();
      if (!mounted) {
        return;
      }
      setState(() => _snapshot = snapshot);
    } catch (_) {
      // The grid stays usable if the cached badge cannot be refreshed.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hotline'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
          TextButton(
            onPressed: () async {
              await widget.onSignOut();
            },
            child: const Text('Sign out'),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8, top: 4),
          child: VersionLabel(client: widget.library.client),
        ),
      ),
      body: Stack(
        children: [
          RefreshIndicator(onRefresh: _reload, child: _buildBody()),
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
              'No issues found in /Hotline/issues/2027/.',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 280,
        childAspectRatio: 0.72,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
      ),
      itemCount: snapshot.issues.length,
      itemBuilder: (context, index) {
        final issue = snapshot.issues[index];
        final cover = snapshot.covers[issue.baseName];
        final cached = snapshot.cachedHandles.contains(issue.issue.handle);
        return InkWell(
          onTap: _opening == null ? () => _open(issue) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1C1C),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: cover == null
                      ? const Center(child: Icon(Icons.menu_book, size: 48))
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(cover, fit: BoxFit.cover),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Text(issue.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              if (cached)
                const Text(
                  'Cached',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
            ],
          ),
        );
      },
    );
  }
}
