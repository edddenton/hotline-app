import 'package:material_ui/material_ui.dart';

/// Startup status kept above the system navigation bar.
class SplashSyncStatus extends StatelessWidget {
  const SplashSyncStatus({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(bottom: inset + 48),
        child: Material(
          type: MaterialType.transparency,
          child: Text(
            status,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
              fontFamily: 'Michroma',
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}
