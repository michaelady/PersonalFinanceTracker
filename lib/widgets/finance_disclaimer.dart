import 'package:material_ui/material_ui.dart';

import '../theme/zentho_colors.dart';

/// Shown in the product so Zentho is not mistaken for a bank or an adviser.
class FinanceDisclaimer extends StatelessWidget {
  const FinanceDisclaimer({super.key});

  static const message =
      'Zentho is a personal finance tracker, not financial, investment, or tax advice. '
      'It does not hold, send, or receive money.';

  @override
  Widget build(BuildContext context) {
    return Text(
      message,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: ZenthoColors.inkMuted,
          ),
    );
  }
}
