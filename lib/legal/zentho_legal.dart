/// Public legal URLs shown in the Android and web clients.
///
/// Override at build time with
/// `--dart-define=PRIVACY_POLICY_URL=...`,
/// `--dart-define=ACCOUNT_DELETION_URL=...`, or
/// `--dart-define=DISCLAIMER_URL=...`.
abstract final class ZenthoLegal {
  static const privacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
    defaultValue: 'https://michaelady.github.io/zentho-site/privacy.html',
  );

  /// Play requires a web URL where a user can request account deletion
  /// without installing the app again.
  static const accountDeletionUrl = String.fromEnvironment(
    'ACCOUNT_DELETION_URL',
    defaultValue: 'https://michaelady.github.io/zentho-site/delete-account.html',
  );

  static const disclaimerUrl = String.fromEnvironment(
    'DISCLAIMER_URL',
    defaultValue: 'https://michaelady.github.io/zentho-site/disclaimer.html',
  );

  static final Uri privacyPolicyUri = Uri.parse(privacyPolicyUrl);
  static final Uri accountDeletionUri = Uri.parse(accountDeletionUrl);
  static final Uri disclaimerUri = Uri.parse(disclaimerUrl);
}
