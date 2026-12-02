/// Public legal URLs shown in the Android and web clients.
///
/// Override at build time with
/// `--dart-define=PRIVACY_POLICY_URL=https://example.com/privacy` or
/// `--dart-define=ACCOUNT_DELETION_URL=https://example.com/delete-account`.
abstract final class ZenthoLegal {
  static const privacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
    defaultValue:
        'https://michaelady.github.io/PersonalFinanceTracker/privacy.html',
  );

  /// Play requires a web URL where a user can request account deletion
  /// without installing the app again.
  static const accountDeletionUrl = String.fromEnvironment(
    'ACCOUNT_DELETION_URL',
    defaultValue:
        'https://michaelady.github.io/PersonalFinanceTracker/delete-account.html',
  );

  static final Uri privacyPolicyUri = Uri.parse(privacyPolicyUrl);
  static final Uri accountDeletionUri = Uri.parse(accountDeletionUrl);
}
