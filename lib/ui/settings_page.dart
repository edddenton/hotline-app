import 'package:material_ui/material_ui.dart';

import '../app_version.dart';
import '../library/issue_cache.dart';
import '../library/library_service.dart';
import '../settings/app_settings.dart';
import '../theme/call_log_background.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.library,
    required this.onSignOut,
    required this.onCheckForUpdates,
    required this.onClearSplash,
    required this.onOpenDiagnostics,
  });

  final LibraryService library;
  final Future<void> Function() onSignOut;
  final Future<void> Function() onCheckForUpdates;
  final Future<void> Function() onClearSplash;
  final Future<void> Function() onOpenDiagnostics;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  CacheUsage? _usage;
  AppSettings? _settings;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final settings = await widget.library.settings();
    final usage = await (await widget.library.cacheStore()).usage();
    if (!mounted) {
      return;
    }
    setState(() {
      _settings = settings;
      _usage = usage;
    });
  }

  Future<void> _setCap(int bytes) async {
    final settings = await widget.library.settings();
    settings.cacheCapBytes = bytes;
    await widget.library.settingsStore.save(settings);
    await widget.library.enforceCachePolicy();
    await _reload();
  }

  Future<void> _clearCache() async {
    setState(() => _busy = true);
    try {
      await widget.library.clearCache();
      await _reload();
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final usage = _usage;
    return CallLogBackground(
      child: Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: settings == null || usage == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('Cache usage: ${formatBytes(usage.bytes)}'),
                Text('${usage.issueCount} cached issues'),
                const SizedBox(height: 12),
                const Text('Cache size cap'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final choice in AppSettings.cacheCapChoices)
                      ChoiceChip(
                        label: Text(formatBytes(choice)),
                        selected: settings.cacheCapBytes == choice,
                        onSelected: _busy ? null : (_) => _setCap(choice),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _clearCache,
                  child: const Text('Clear cache'),
                ),
                const SizedBox(height: 24),
                Text(HotlineVersion.label),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _busy ? null : widget.onCheckForUpdates,
                  child: const Text('Check for updates'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _busy ? null : widget.onOpenDiagnostics,
                  child: const Text('Diagnostics'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          await widget.onClearSplash();
                        },
                  child: const Text('Clear splash'),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          await widget.onSignOut();
                          if (context.mounted) {
                            Navigator.of(context).pop();
                          }
                        },
                  child: const Text('Sign out'),
                ),
              ],
            ),
    ),
    );
  }
}
