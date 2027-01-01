import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../updates/update_checker.dart';

Future<void> showUpdateDialog({
  required BuildContext context,
  required AppRelease release,
  required UpdateChecker checker,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _UpdateDialog(release: release, checker: checker),
  );
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.release, required this.checker});

  final AppRelease release;
  final UpdateChecker checker;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _busy = false;
  String? _status;

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      if (Platform.isWindows) {
        final url = widget.release.windowsDownloadUrl;
        if (url == null) {
          throw StateError('This release has no Windows download.');
        }
        final opened = await launchUrl(
          Uri.parse(url),
          mode: LaunchMode.externalApplication,
        );
        if (!opened) {
          throw StateError('Could not open the download.');
        }
        if (mounted) {
          Navigator.of(context).pop();
        }
        return;
      }

      final url = widget.release.apkUrl;
      if (url == null) {
        throw StateError('This release has no Android download.');
      }
      final directory = await getTemporaryDirectory();
      final apk = File('${directory.path}/hotline-update.apk');
      await widget.checker.downloadApk(url, apk);
      const channel = MethodChannel('hotline/install');
      final result = await channel.invokeMethod<String>('installApk', {
        'path': apk.path,
      });
      if (!mounted) {
        return;
      }
      if (result == 'needs_permission') {
        setState(() {
          _status =
              'Allow Hotline to install apps, then tap Download again.';
        });
        return;
      }
      Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() => _status = 'Could not download the update.');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final notes = widget.release.notes.isEmpty
        ? 'A newer Hotline release is available.'
        : widget.release.notes;
    return AlertDialog(
      title: Text('Update ${widget.release.tag}'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(notes),
            if (_status != null) ...[
              const SizedBox(height: 12),
              Text(_status!),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Later'),
        ),
        FilledButton(
          onPressed: _busy ? null : _download,
          child: Text(_busy ? 'Downloading…' : 'Download'),
        ),
      ],
    );
  }
}
