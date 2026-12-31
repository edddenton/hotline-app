import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_version.dart';
import '../mega/mega_client.dart';

class VersionLabel extends StatelessWidget {
  const VersionLabel({super.key, required this.client});

  final MegaClient client;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: () => showMegaDiagnostics(context, client),
      child: const Text(
        HotlineVersion.label,
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white38, fontSize: 12),
      ),
    );
  }
}

class CopyDiagnosticsButton extends StatelessWidget {
  const CopyDiagnosticsButton({super.key, required this.client});

  final MegaClient client;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => copyMegaDiagnostics(context, client),
      child: const Text('Copy diagnostics'),
    );
  }
}

Future<void> copyMegaDiagnostics(BuildContext context, MegaClient client) async {
  await Clipboard.setData(ClipboardData(text: client.diagnosticsText));
  if (!context.mounted) {
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Diagnostics copied.')),
  );
}

Future<void> showMegaDiagnostics(BuildContext context, MegaClient client) {
  return showDialog<void>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: const Text('Diagnostics'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: SelectableText(client.diagnosticsText),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () async {
              await copyMegaDiagnostics(context, client);
            },
            child: const Text('Copy diagnostics'),
          ),
        ],
      );
    },
  );
}
