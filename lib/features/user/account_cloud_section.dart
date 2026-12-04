import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/auth/auth_service.dart';
import '../../data/repositories/finance_repository.dart';
import '../../legal/zentho_legal.dart';

/// Account sign-in, encrypted sync, and account deletion.
///
/// Unsigned-in use stays on this device. The same controls are on first-run,
/// Settings, and User.
class AccountCloudSection extends StatelessWidget {
  const AccountCloudSection({
    super.key,
    this.compact = false,
  });

  /// Tighter copy for the first-run screen. Sign-in controls stay the same.
  final bool compact;

  static const googleSignInLabel = 'Sign in with Google';

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<FinanceRepository>();
    final theme = Theme.of(context);
    final user = repo.signedInUser;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          compact ? 'Sign in' : 'Account',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          compact
              ? 'Sign in with Google or email to load a ledger you already keep '
                  'online, or skip and set up this device. You can do this later '
                  'on the User page.'
              : 'Sign in with Google or email to keep an encrypted copy online. '
                  'Unsigned-in use stays on this device. Household invite links '
                  'are separate and do not log you in.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        if (user != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.cloud_done_outlined),
            title: Text('Signed in as ${user.label}'),
            subtitle: Text(_statusLine(repo)),
          ),
          if (repo.emailVerificationRequired) ...[
            const _Warning(
              'Verify your email before sync. Zentho will not upload the ledger until then. '
              'Check spam if the message is missing.',
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: repo.accountSyncing
                      ? null
                      : () => _run(
                            context,
                            () => repo.resendVerificationEmail(),
                            success: 'Verification email sent',
                          ),
                  child: const Text('Resend email'),
                ),
                FilledButton(
                  onPressed: repo.accountSyncing
                      ? null
                      : () => _run(
                            context,
                            () => repo.refreshEmailVerification(),
                            success: repo.emailVerificationRequired
                                ? 'Still waiting for verification'
                                : 'Email verified',
                          ),
                  child: const Text("I've verified"),
                ),
              ],
            ),
          ] else if (repo.vaultNeedsSetup || repo.vaultNeedsUnlock)
            _VaultLock(needsSetup: repo.vaultNeedsSetup),
          if (repo.vaultEnabled && repo.vaultUnlocked && repo.recoveryKey != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _showRecoveryKey(context, repo.recoveryKey!),
                icon: const Icon(Icons.key_outlined),
                label: const Text('Export recovery key'),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: repo.accountSyncing ? null : () => repo.signOut(),
                child: const Text('Sign out'),
              ),
              TextButton(
                onPressed: repo.accountSyncing
                    ? null
                    : () => _confirmDelete(context, repo),
                child: Text(
                  'Delete account',
                  style: TextStyle(color: Colors.red.shade800),
                ),
              ),
            ],
          ),
        ] else ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.cloud_off_outlined),
            title: const Text('Using this device only'),
            subtitle: Text(
              repo.accountSyncError ??
                  (repo.cloudAccountsAvailable
                      ? 'Sign in to sync accounts, transactions, and holdings. '
                          'They are encrypted with a passphrase before upload.'
                      : 'Online sync is not available until the Firebase config is filled in.'),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: !repo.cloudAccountsAvailable || repo.accountSyncing
                  ? null
                  : () => _signInGoogle(context, repo),
              icon: repo.accountSyncing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.login),
              label: const Text(googleSignInLabel),
            ),
          ),
          if (repo.cloudAccountsAvailable) ...[
            const SizedBox(height: 16),
            const _EmailAuthForm(),
          ],
        ],
      ],
    );
  }

  static String _statusLine(FinanceRepository repo) {
    final parts = <String>[];
    if (repo.accountSyncing) {
      parts.add('Syncing…');
    } else if (repo.vaultNeedsSetup) {
      parts.add('Passphrase not created yet');
    } else if (repo.vaultNeedsUnlock) {
      parts.add('Encrypted sync is locked');
    } else if (repo.lastCloudSyncedAt != null) {
      parts.add(
        'Last synced ${DateFormat.yMMMd().add_jm().format(repo.lastCloudSyncedAt!.toLocal())}',
      );
    } else if (!repo.emailVerificationRequired) {
      parts.add('Not synced yet');
    }
    if (repo.accountSyncMessage != null) {
      parts.add(repo.accountSyncMessage!);
    }
    if (repo.accountSyncError != null) {
      parts.add(repo.accountSyncError!);
    }
    return parts.join('\n');
  }

  static Future<void> _signInGoogle(
    BuildContext context,
    FinanceRepository repo,
  ) {
    return _run(
      context,
      () => repo.signInWithGoogle(),
      success: repo.accountSyncMessage ??
          'Signed in as ${repo.signedInUser?.label ?? 'Google'}',
    );
  }

  static Future<void> _run(
    BuildContext context,
    Future<void> Function() action, {
    required String success,
  }) async {
    try {
      await action();
      if (!context.mounted) return;
      final message = context.read<FinanceRepository>().accountSyncMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message ?? success)),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(signInErrorMessage(e))),
      );
    }
  }

  static Future<void> _showRecoveryKey(BuildContext context, String key) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _RecoveryKeyDialog(recoveryKey: key),
    );
  }

  static Future<void> _confirmDelete(
    BuildContext context,
    FinanceRepository repo,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This removes the encrypted ledger in the cloud and the sign-in '
          'itself. The copy on this device stays until you clear all data. '
          'This cannot be undone. If you cannot sign in, use the deletion '
          'page linked from the privacy policy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => launchUrl(
              ZenthoLegal.accountDeletionUri,
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('Deletion page'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _run(
      context,
      () => repo.deleteCloudAccount(),
      success: 'Account deleted',
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
    );
  }
}

class _EmailAuthForm extends StatefulWidget {
  const _EmailAuthForm();

  @override
  State<_EmailAuthForm> createState() => _EmailAuthFormState();
}

class _EmailAuthFormState extends State<_EmailAuthForm> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _create = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<FinanceRepository>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: const InputDecoration(labelText: 'Email'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _password,
          obscureText: true,
          decoration: InputDecoration(
            labelText: _create ? 'Password (at least 8 characters)' : 'Password',
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonal(
              onPressed: repo.accountSyncing ? null : () => _submit(repo),
              child: Text(_create ? 'Create account' : 'Sign in with email'),
            ),
            TextButton(
              onPressed: repo.accountSyncing
                  ? null
                  : () => setState(() => _create = !_create),
              child: Text(_create ? 'Have an account? Sign in' : 'Create account'),
            ),
          ],
        ),
        if (_create)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Creating an account sends a verification email. Sync stays off until you verify.',
            ),
          ),
      ],
    );
  }

  Future<void> _submit(FinanceRepository repo) async {
    final email = _email.text.trim();
    final password = _password.text;
    await AccountCloudSection._run(
      context,
      () => _create
          ? repo.signUpWithEmail(email: email, password: password)
          : repo.signInWithEmail(email: email, password: password),
      success: _create ? 'Account created' : 'Signed in',
    );
  }
}

class _VaultLock extends StatefulWidget {
  const _VaultLock({required this.needsSetup});

  final bool needsSetup;

  @override
  State<_VaultLock> createState() => _VaultLockState();
}

class _VaultLockState extends State<_VaultLock> {
  final _passphrase = TextEditingController();
  final _confirm = TextEditingController();
  final _recovery = TextEditingController();
  var _understand = false;
  var _useRecovery = false;

  @override
  void dispose() {
    _passphrase.dispose();
    _confirm.dispose();
    _recovery.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<FinanceRepository>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.needsSetup
              ? 'Create a sync passphrase. It encrypts accounts, transactions, '
                  'and holdings on this device before upload. Zentho and Google '
                  'never see the passphrase. If you forget it, it cannot be '
                  'recovered — only a recovery key you save yourself can open the cloud copy.'
              : 'This account is encrypted. Enter the passphrase to sync. '
                  'A forgotten passphrase cannot be recovered.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        if (_useRecovery)
          TextField(
            controller: _recovery,
            decoration: const InputDecoration(labelText: 'Recovery key'),
          )
        else ...[
          TextField(
            controller: _passphrase,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Passphrase'),
          ),
          if (widget.needsSetup) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _confirm,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Confirm passphrase'),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _understand,
              onChanged: (value) => setState(() => _understand = value ?? false),
              title: const Text(
                'I understand a forgotten passphrase cannot be recovered.',
              ),
            ),
          ],
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: repo.accountSyncing ? null : _submit,
              child: Text(widget.needsSetup ? 'Create passphrase' : 'Unlock'),
            ),
            TextButton(
              onPressed: () => setState(() => _useRecovery = !_useRecovery),
              child: Text(
                _useRecovery ? 'Use passphrase' : 'Use recovery key',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _submit() async {
    final repo = context.read<FinanceRepository>();
    if (widget.needsSetup && !_useRecovery) {
      if (!_understand) {
        _snack('Confirm that a forgotten passphrase cannot be recovered.');
        return;
      }
      if (_passphrase.text != _confirm.text) {
        _snack('Passphrases do not match.');
        return;
      }
      try {
        final recovery = await repo.createSyncPassphrase(_passphrase.text);
        if (!mounted) return;
        await AccountCloudSection._showRecoveryKey(context, recovery);
      } catch (e) {
        if (!mounted) return;
        _snack(signInErrorMessage(e));
      }
      return;
    }
    await AccountCloudSection._run(
      context,
      () => _useRecovery
          ? repo.unlockWithRecoveryKey(_recovery.text)
          : repo.unlockSyncPassphrase(_passphrase.text),
      success: 'Encrypted sync unlocked',
    );
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

class _RecoveryKeyDialog extends StatefulWidget {
  const _RecoveryKeyDialog({required this.recoveryKey});

  final String recoveryKey;

  @override
  State<_RecoveryKeyDialog> createState() => _RecoveryKeyDialogState();
}

class _RecoveryKeyDialogState extends State<_RecoveryKeyDialog> {
  var _saved = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Recovery key'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Save this outside Zentho. It can decrypt the cloud copy if you '
            'forget the passphrase. Zentho cannot reset a lost passphrase. '
            'After you unlock with the passphrase, you can export this key again.',
          ),
          const SizedBox(height: 12),
          SelectableText(widget.recoveryKey),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _saved,
            onChanged: (value) => setState(() => _saved = value ?? false),
            title: const Text('I have saved this recovery key somewhere else.'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: widget.recoveryKey));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Recovery key copied')),
            );
          },
          child: const Text('Copy'),
        ),
        FilledButton(
          onPressed: _saved ? () => Navigator.pop(context) : null,
          child: const Text('Close'),
        ),
      ],
    );
  }
}
