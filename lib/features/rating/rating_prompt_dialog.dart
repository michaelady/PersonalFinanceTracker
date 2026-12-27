import 'package:material_ui/material_ui.dart';

import '../../theme/zentho_colors.dart';
import 'rating_copy.dart';

enum RatingPromptAction { openStore, later, noThanks }

/// Dismissible reminder that opens the Play listing. Copy stays neutral.
Future<RatingPromptAction?> showRatingPromptDialog(BuildContext context) {
  return showDialog<RatingPromptAction>(
    context: context,
    barrierDismissible: true,
    builder: (context) => const RatingPromptDialog(),
  );
}

class RatingPromptDialog extends StatelessWidget {
  const RatingPromptDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('rating-prompt-dialog'),
      title: const Text(RatingCopy.dialogTitle),
      content: const Text(RatingCopy.dialogBody),
      actions: [
        TextButton(
          key: const Key('rating-prompt-no-thanks'),
          onPressed: () => Navigator.pop(context, RatingPromptAction.noThanks),
          child: const Text(RatingCopy.noThanks),
        ),
        TextButton(
          key: const Key('rating-prompt-later'),
          onPressed: () => Navigator.pop(context, RatingPromptAction.later),
          child: const Text(RatingCopy.later),
        ),
        FilledButton(
          key: const Key('rating-prompt-open-store'),
          style: FilledButton.styleFrom(
            backgroundColor: ZenthoColors.tealDeep,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(context, RatingPromptAction.openStore),
          child: const Text(RatingCopy.openStore),
        ),
      ],
    );
  }
}
