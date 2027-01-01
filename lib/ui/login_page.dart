import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../mega/mega_client.dart';
import '../mega/mega_models.dart';
import 'diagnostics.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.client,
    required this.onSignedIn,
    this.bootError,
  });

  final MegaClient client;
  final VoidCallback onSignedIn;
  final String? bootError;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _twoFactor = TextEditingController();
  bool _busy = false;
  bool _needsTwoFactor = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.bootError;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _twoFactor.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.client.login(
        email: _email.text,
        password: _password.text,
        twoFactorCode: _needsTwoFactor ? _twoFactor.text : null,
      );
      _password.clear();
      _twoFactor.clear();
      widget.onSignedIn();
    } on MegaTwoFactorRequired {
      setState(() {
        _needsTwoFactor = true;
        _error = 'Enter the 6-digit code from your authenticator app.';
      });
    } on MegaException catch (error) {
      setState(() => _error = error.message);
    } catch (error) {
      setState(
        () => _error = error is SocketException
            ? 'No network connection. Connect and try again.'
            : 'Could not sign in. Check the network and try again.',
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Hotline',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Sign in with your MEGA account. Credentials stay on this device.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.username],
                        decoration: const InputDecoration(
                          labelText: 'MEGA email',
                        ),
                        enabled: !_busy,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        obscureText: true,
                        autofillHints: const [AutofillHints.password],
                        decoration: const InputDecoration(
                          labelText: 'Password',
                        ),
                        enabled: !_busy,
                        onSubmitted: (_) => _submit(),
                      ),
                      if (_needsTwoFactor) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _twoFactor,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '2FA code',
                          ),
                          enabled: !_busy,
                          onSubmitted: (_) => _submit(),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                        CopyDiagnosticsButton(client: widget.client),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Sign in'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: VersionLabel(client: widget.client),
          ),
        ],
      ),
    );
  }
}
