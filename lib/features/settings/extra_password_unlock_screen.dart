import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/auth/auth_service.dart';
import '../../data/repositories/finance_repository.dart';
import '../../theme/zentho_colors.dart';

/// Shown when this device already has an extra-password ledger.
/// A fresh install never reaches this screen.
class ExtraPasswordUnlockScreen extends StatefulWidget {
  const ExtraPasswordUnlockScreen({super.key});

  @override
  State<ExtraPasswordUnlockScreen> createState() =>
      _ExtraPasswordUnlockScreenState();
}

class _ExtraPasswordUnlockScreenState extends State<ExtraPasswordUnlockScreen> {
  final _password = TextEditingController();
  var _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    setState(() => _busy = true);
    final repo = context.read<FinanceRepository>();
    try {
      await repo.unlockLocalLedger(_password.text);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(signInErrorMessage(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 32),
            Text('Extra password', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(
              'This device’s ledger is protected by the extra password you '
              'turned on. Enter it to open your data. A forgotten password '
              'cannot be reset. Zentho will not replace the encrypted copy.',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            TextField(
              key: const Key('extra-password-unlock'),
              controller: _password,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Extra password'),
              onSubmitted: (_) => _busy ? null : _unlock(),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _unlock,
              child: Text(_busy ? 'Opening…' : 'Unlock'),
            ),
            const SizedBox(height: 12),
            Text(
              'New installs do not ask for this. It stays off until you turn '
              'it on in Settings.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: ZenthoColors.inkMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
