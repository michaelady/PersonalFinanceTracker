/// Neutral Play-policy copy for rating and feedback.
///
/// The prompt invites a rating and honest feedback. It does not suggest a
/// star count, show stars, or ask a leading opinion question.
abstract final class RatingCopy {
  static const settingsTitle = 'Rate & Feedback';
  static const settingsSubtitle =
      'Rate Zentho and share feedback on Google Play';

  static const dialogTitle = 'Rate & Feedback';
  static const dialogBody =
      'You can rate Zentho and share honest feedback on Google Play.';

  static const openStore = 'Open Google Play';
  static const later = 'Later';
  static const noThanks = 'No thanks';
}
