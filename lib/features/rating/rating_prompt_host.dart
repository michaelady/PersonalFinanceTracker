import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/finance_repository.dart';
import '../walkthrough/walkthrough_controller.dart';
import 'rating_prompt_controller.dart';
import 'rating_prompt_dialog.dart';

/// Records a session and, on Android, may show the dismissible Play reminder.
class RatingPromptHost extends StatefulWidget {
  const RatingPromptHost({super.key, required this.child});

  final Widget child;

  @override
  State<RatingPromptHost> createState() => _RatingPromptHostState();
}

class _RatingPromptHostState extends State<RatingPromptHost> {
  var _started = false;
  var _dialogOpen = false;
  var _showScheduled = false;

  RatingPromptController? _ratingOf(
    BuildContext context, {
    bool listen = false,
  }) {
    try {
      return Provider.of<RatingPromptController>(context, listen: listen);
    } on ProviderNotFoundException {
      return null;
    }
  }

  WalkthroughController? _tourOf(BuildContext context, {bool listen = true}) {
    try {
      return Provider.of<WalkthroughController>(context, listen: listen);
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    final rating = _ratingOf(context);
    if (rating == null) return;
    _started = true;
    unawaited(_recordAndMaybeShow());
  }

  Future<void> _recordAndMaybeShow() async {
    final rating = _ratingOf(context);
    if (rating == null) return;
    await rating.recordLaunchIfNeeded();
    if (!mounted) return;
    await _maybeShow();
  }

  Future<void> _maybeShow() async {
    if (!mounted || _dialogOpen) return;
    final rating = _ratingOf(context);
    if (rating == null) return;
    final tour = _tourOf(context, listen: false);
    // Wait until the tour has loaded. It starts hidden, then may appear.
    if (tour != null && !tour.ready) return;
    final tourVisible = tour?.visible ?? false;
    final transactions = context.read<FinanceRepository>().transactions.length;
    final show = await rating.shouldPresent(
      savedTransactionCount: transactions,
      tourVisible: tourVisible,
    );
    if (!show || !mounted || _dialogOpen) return;

    _dialogOpen = true;
    rating.presenting = true;
    final action = await showRatingPromptDialog(context);
    rating.presenting = false;
    _dialogOpen = false;
    if (!mounted) return;

    switch (action) {
      case RatingPromptAction.openStore:
        await rating.markOpenedStore();
        final opened = await rating.openListing();
        if (!opened && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open the link')),
          );
        }
      case RatingPromptAction.noThanks:
        await rating.markNeverAsk();
      case RatingPromptAction.later:
      case null:
        await rating.markLater();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tour = _tourOf(context);
    final tourReady = tour == null || tour.ready;
    final tourVisible = tour?.visible ?? false;
    if (_started && tourReady && !tourVisible && !_dialogOpen) {
      _scheduleMaybeShow();
    }
    return widget.child;
  }

  void _scheduleMaybeShow() {
    if (_showScheduled || _dialogOpen) return;
    _showScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showScheduled = false;
      unawaited(_maybeShow());
    });
  }
}
