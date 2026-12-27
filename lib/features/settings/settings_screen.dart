import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../branding/zentho_logo.dart';
import '../../data/auth/auth_service.dart';
import '../../data/repositories/finance_repository.dart';
import '../../domain/models/models.dart';
import '../../domain/services/money_math.dart';
import '../../domain/services/csv_data_exchange.dart';
import '../../legal/zentho_legal.dart';
import '../../legal/zentho_version.dart';
import '../../theme/zentho_colors.dart';
import '../../widgets/finance_disclaimer.dart';
import '../../widgets/responsive.dart';
import '../accounts/accounts_screen.dart';
import '../bills/bill_scan_flow.dart';
import '../reports/reports_screen.dart';
import '../user/account_cloud_section.dart';
import '../user/user_screen.dart';
import '../rating/play_store_listing.dart';
import '../rating/rating_copy.dart';
import '../rating/rating_prompt_controller.dart';
import '../rating/rating_prompt_store.dart';
import '../walkthrough/walkthrough_controller.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<FinanceRepository>();
    final settings = repo.settings;

    return AtmosphereBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Settings')),
        body: AppScaffoldBody(
          child: ListView(
            children: [
              const ZenthoWordmark(showTagline: true, compact: true),
              const SizedBox(height: 24),
              const AccountCloudSection(),
              const SizedBox(height: 8),
              SwitchListTile(
                key: const Key('extra-password-encryption'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Extra password'),
                subtitle: Text(
                  repo.extraPasswordEncryptionEnabled
                      ? 'On. An additional password protects the ledger. '
                          'Turn off and confirm that password to store it in '
                          'normal app storage again.'
                      : 'Off. The ledger stays in normal app storage and '
                          'nothing asks for an extra password. Turn on to set one.',
                ),
                value: repo.extraPasswordEncryptionEnabled,
                activeThumbColor: ZenthoColors.tealDeep,
                onChanged: (value) => _setExtraPassword(context, repo, value),
              ),
              const SizedBox(height: 24),
              Text('Household', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person_outline),
                title: const Text('User & sharing'),
                subtitle: Text(
                  settings.householdSharingEnabled
                      ? 'Household sharing on · manage invite link'
                      : 'Profile, invite link, clear all data',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const UserScreen()),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: settings.activeProfileId,
                decoration: const InputDecoration(labelText: 'Active profile'),
                items: [
                  for (final p in repo.profiles)
                    DropdownMenuItem(value: p.id, child: Text(p.name)),
                ],
                onChanged: (id) {
                  if (id != null) repo.setActiveProfile(id);
                },
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show shared'),
                value: settings.showShared,
                activeThumbColor: ZenthoColors.tealDeep,
                onChanged: (v) => repo.setVisibilityFilters(showShared: v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show private'),
                value: settings.showPrivate,
                activeThumbColor: ZenthoColors.private,
                onChanged: (v) => repo.setVisibilityFilters(showPrivate: v),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => _addProfile(context, repo),
                child: const Text('Add household profile'),
              ),
              const SizedBox(height: 24),
              Text('Currency', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: settings.mainCurrency,
                decoration: const InputDecoration(labelText: 'Main currency'),
                items: [
                  for (final r in repo.rates)
                    DropdownMenuItem(value: r.code, child: Text(r.code)),
                ],
                onChanged: (code) {
                  if (code != null) repo.setMainCurrency(code);
                },
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  repo.ratesRefreshing
                      ? 'Refreshing exchange rates…'
                      : 'Rates (1 unit → ${settings.mainCurrency})',
                ),
                subtitle: Text(
                  [
                    if (repo.ratesSource != null) 'Source: ${repo.ratesSource}',
                    if (repo.ratesUpdatedAt != null)
                      'Updated: ${repo.ratesUpdatedAt!.toLocal()}',
                    if (repo.ratesError != null) repo.ratesError!,
                    'Includes CHF & RON. Editable offline.',
                  ].join('\n'),
                ),
                trailing: IconButton(
                  tooltip: 'Refresh online',
                  onPressed: repo.ratesRefreshing
                      ? null
                      : () => repo.refreshRatesOnline(),
                  icon: repo.ratesRefreshing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cloud_sync_outlined),
                ),
              ),
              const SizedBox(height: 8),
              ...repo.rates.map(
                (rate) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(rate.code),
                  subtitle: Text(rate.rateToMain.toStringAsFixed(6)),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _editRate(context, repo, rate),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Market data',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.key_outlined),
                title: const Text('Finnhub key (optional)'),
                subtitle: Text(
                  repo.finnhubToken != null && repo.finnhubToken!.isNotEmpty
                      ? 'Saved on this device only'
                      : 'Personal key for live stock quotes',
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editFinnhubToken(context, repo),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.show_chart_outlined),
                title: const Text('Alpha Vantage key (optional)'),
                subtitle: Text(
                  repo.alphaVantageToken != null &&
                          repo.alphaVantageToken!.isNotEmpty
                      ? 'Saved on this device only'
                      : 'Personal key for daily price history',
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editAlphaVantageToken(context, repo),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.timeline_outlined),
                title: const Text('Twelve Data key (optional)'),
                subtitle: Text(
                  repo.twelveDataToken != null &&
                          repo.twelveDataToken!.isNotEmpty
                      ? 'Saved on this device only'
                      : 'Backup key for daily price history',
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editTwelveDataToken(context, repo),
              ),
              const SizedBox(height: 16),
              Text('Data', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.account_balance_outlined),
                title: const Text('Accounts'),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AccountsScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.insights_outlined),
                title: const Text('Reports'),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AtmosphereBackground(
                      child: Scaffold(
                        backgroundColor: Colors.transparent,
                        appBar: AppBar(title: const Text('Reports')),
                        body: const ReportsScreen(),
                      ),
                    ),
                  ),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.download_outlined),
                title: const Text('Export all data (CSV)'),
                subtitle: const Text(
                  'Full backup plus ledger and balances sheets for spreadsheets',
                ),
                onTap: () => _exportCsv(context, repo),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.upload_file_outlined),
                title: const Text('Import CSV'),
                subtitle: const Text(
                  'Full Zentho export (replaces all), bank CSV, or Yahoo '
                  'Finance lots',
                ),
                onTap: () => _importCsv(context, repo),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.document_scanner_outlined),
                title: const Text('Scan bill or invoice'),
                subtitle: const Text(
                  'Photo or paste text, then add categorized expenses',
                ),
                onTap: () => BillScanFlow.start(context),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.delete_forever_outlined,
                  color: Colors.red.shade700,
                ),
                title: const Text('Clear all data'),
                subtitle: const Text('Wipe this device and return to setup'),
                onTap: () => _clearAll(context, repo),
              ),
              const SizedBox(height: 24),
              Text('Help', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              ListTile(
                key: const Key('replay-walkthrough'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.explore_outlined),
                title: const Text('Replay walkthrough'),
                subtitle: const Text(
                  'A short tour of Home, Activity, and the other tabs',
                ),
                onTap: () {
                  final tour = context.read<WalkthroughController>();
                  Navigator.of(context).pop();
                  tour.replay();
                },
              ),
              ListTile(
                key: const Key('rate-and-feedback'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.rate_review_outlined),
                title: const Text(RatingCopy.settingsTitle),
                subtitle: const Text(RatingCopy.settingsSubtitle),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => _openRateAndFeedback(context),
              ),
              const SizedBox(height: 24),
              Text('About', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.info_outline),
                title: const Text('Version'),
                subtitle: Text(ZenthoVersion.display),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.gavel_outlined),
                title: const Text('Disclaimer'),
                subtitle: const Text(
                  'Zentho is a tracker. It does not hold or move money.',
                ),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => _openUri(context, ZenthoLegal.disclaimerUri),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacy policy'),
                subtitle: const Text(
                  'How Zentho stores financial data on this device and in the cloud',
                ),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => _openUri(context, ZenthoLegal.privacyPolicyUri),
              ),
              const SizedBox(height: 24),
              const FinanceDisclaimer(),
              const SizedBox(height: 8),
              Text(
                'Offline-first. An extra password is off unless you turn it on. '
                'If you sign in without one, the online copy follows your account. '
                'Household invite links are separate. Market quotes are delayed.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _setExtraPassword(
    BuildContext context,
    FinanceRepository repo,
    bool enable,
  ) async {
    final password = TextEditingController();
    final confirm = TextEditingController();
    var understand = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(enable ? 'Set extra password' : 'Turn off extra password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                enable
                    ? 'This password is in addition to sign-in. Zentho cannot '
                        'reset it. The ledger on this device is sealed, and an '
                        'online copy is rewritten with the same password.'
                    : 'Enter the extra password. Zentho decrypts the ledger '
                        'back into normal app storage. A wrong password changes nothing.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Extra password'),
              ),
              if (enable) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: confirm,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Confirm password'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: understand,
                  onChanged: (value) =>
                      setLocal(() => understand = value ?? false),
                  title: const Text(
                    'I understand a forgotten password cannot be recovered.',
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(enable ? 'Turn on' : 'Turn off'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) {
      password.dispose();
      confirm.dispose();
      return;
    }
    if (enable) {
      if (!understand) {
        password.dispose();
        confirm.dispose();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Confirm that a forgotten password cannot be recovered.'),
          ),
        );
        return;
      }
      if (password.text != confirm.text) {
        password.dispose();
        confirm.dispose();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Passwords do not match.')),
        );
        return;
      }
    }
    try {
      if (enable) {
        final recovery = await repo.enableExtraPasswordEncryption(password.text);
        if (!context.mounted) return;
        await AccountCloudSection.showRecoveryKey(context, recovery);
      } else {
        await repo.disableExtraPasswordEncryption(password.text);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Extra password is off. Data is in normal app storage.'),
          ),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(signInErrorMessage(e))),
      );
    } finally {
      password.dispose();
      confirm.dispose();
    }
  }

  Future<void> _openUri(BuildContext context, Uri uri) async {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (launched || !context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Could not open the link')));
  }

  Future<void> _openRateAndFeedback(BuildContext context) async {
    RatingPromptController? rating;
    try {
      rating = context.read<RatingPromptController>();
    } on ProviderNotFoundException {
      rating = null;
    }
    if (rating != null) {
      await rating.markOpenedStore();
    } else {
      await RatingPromptStore().markOpenedStore();
    }
    final opened = rating != null
        ? await rating.openListing()
        : await PlayStoreListing().open();
    if (opened || !context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Could not open the link')));
  }

  Future<void> _clearAll(BuildContext context, FinanceRepository repo) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear all data?'),
        content: const Text(
          'This permanently removes all Zentho data on this device and '
          'returns you to setup. Export a CSV first if you might need it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear all'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await repo.clearAllData();
    if (!context.mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('All data cleared')));
  }

  Future<void> _addProfile(BuildContext context, FinanceRepository repo) async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add profile'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true && controller.text.trim().isNotEmpty) {
      await repo.addProfile(controller.text.trim());
    }
    controller.dispose();
  }

  Future<void> _editRate(
    BuildContext context,
    FinanceRepository repo,
    CurrencyRate rate,
  ) async {
    final controller = TextEditingController(text: rate.rateToMain.toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Rate for ${rate.code}'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: '1 ${rate.code} in ${repo.settings.mainCurrency}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final value = MoneyMath.parseUserAmount(controller.text);
      if (value != null && value > 0) {
        await repo.upsertRate(
          CurrencyRate(
            code: rate.code,
            rateToMain: value,
            updatedAt: DateTime.now(),
          ),
        );
      }
    }
    controller.dispose();
  }

  Future<void> _editFinnhubToken(
    BuildContext context,
    FinanceRepository repo,
  ) async {
    final controller = TextEditingController(text: repo.finnhubToken ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Finnhub key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Optional. Stored only on this device — never synced or exported. '
              'Get a free key at finnhub.io to enable live quotes. Free keys '
              'cover US listings only; a paid plan is needed for other '
              'exchanges. Leave blank to use the built-in default (if any).',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Key',
                hintText: 'Paste key',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              controller.clear();
              Navigator.pop(context, true);
            },
            child: const Text('Clear'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await repo.setFinnhubToken(controller.text);
    }
    controller.dispose();
  }

  Future<void> _editAlphaVantageToken(
    BuildContext context,
    FinanceRepository repo,
  ) async {
    final controller = TextEditingController(
      text: repo.alphaVantageToken ?? '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Alpha Vantage key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Optional. Stored only on this device — never synced or exported. '
              'Used for daily price history and charts. Get a free key at '
              'alphavantage.co. Leave blank to use the built-in default (if any).',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Key',
                hintText: 'Paste key',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              controller.clear();
              Navigator.pop(context, true);
            },
            child: const Text('Clear'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await repo.setAlphaVantageToken(controller.text);
    }
    controller.dispose();
  }

  Future<void> _editTwelveDataToken(
    BuildContext context,
    FinanceRepository repo,
  ) async {
    final controller = TextEditingController(text: repo.twelveDataToken ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Twelve Data key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Optional. Stored only on this device — never synced or exported. '
              'Backup source for daily price history. Get a free key at '
              'twelvedata.com. Leave blank to use the built-in default (if any).',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Key',
                hintText: 'Paste key',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              controller.clear();
              Navigator.pop(context, true);
            },
            child: const Text('Clear'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await repo.setTwelveDataToken(controller.text);
    }
    controller.dispose();
  }

  Future<void> _exportCsv(BuildContext context, FinanceRepository repo) async {
    try {
      final exported = repo.exportFullCsv();
      final bytes = utf8.encode(exported.csvBody);
      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'Export Zentho data',
        fileName: exported.fileName,
        type: FileType.custom,
        allowedExtensions: const ['csv'],
        bytes: Uint8List.fromList(bytes),
      );
      if (!context.mounted) return;
      if (savedPath == null) {
        await Clipboard.setData(ClipboardData(text: exported.csvBody));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Export copied to clipboard (save canceled)'),
          ),
        );
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Exported ${exported.fileName}')));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _importCsv(BuildContext context, FinanceRepository repo) async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv'],
        withData: true,
      );
      if (result == null) return;
      final bytes = result.files.single.bytes;
      if (bytes == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not read CSV bytes')),
          );
        }
        return;
      }
      final csvBody = utf8.decode(bytes, allowMalformed: true);

      if (CsvDataExchange.looksLikeFullExport(csvBody)) {
        if (!context.mounted) return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Replace all data?'),
            content: const Text(
              'This file is a full Zentho export. Importing it will replace '
              'settings, profiles, accounts, categories, transactions, '
              'budgets, goals, holdings, share transactions, and rates.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Replace'),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
      }

      final importResult = await repo.importCsv(csvBody);
      if (!context.mounted) return;
      if (importResult.isFullReplace) {
        final warningCount = importResult.full?.warnings.length ?? 0;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              warningCount == 0
                  ? 'Full data import complete'
                  : 'Full data import complete ($warningCount warning'
                        '${warningCount == 1 ? '' : 's'})',
            ),
          ),
        );
      } else if (importResult.yahooLots != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(importResult.yahooLots!.summary)),
        );
      } else {
        final tx = importResult.transactions!;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported ${tx.transactions.length} transaction'
              '${tx.transactions.length == 1 ? '' : 's'}, '
              'skipped ${tx.skippedRows}',
            ),
          ),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Import failed: $e')));
    }
  }
}
