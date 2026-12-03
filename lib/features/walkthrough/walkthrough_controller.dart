import 'package:flutter/foundation.dart';

import '../../data/persistence/local_store.dart';
import 'walkthrough_steps.dart';

/// Local tour state. The seen/pending flags live in SharedPreferences, not
/// in the ledger snapshot, so they are never uploaded.
class WalkthroughController extends ChangeNotifier {
  WalkthroughController({LocalStore? store}) : _store = store ?? LocalStore();

  final LocalStore _store;

  bool visible = false;
  int index = 0;
  bool ready = false;

  List<WalkthroughStep> get steps => WalkthroughSteps.all;
  WalkthroughStep get current => steps[index];
  bool get isFirst => index == 0;
  bool get isLast => index == steps.length - 1;

  /// Call once when the main shell is on screen.
  Future<void> sync({required bool onboardingComplete}) async {
    var seen = await _store.walkthroughSeen();
    var pending = await _store.walkthroughPending();
    if (onboardingComplete && !seen && !pending) {
      await _store.markWalkthroughSeen();
      seen = true;
      pending = false;
    }
    ready = true;
    if (!seen && pending) {
      visible = true;
      index = 0;
    }
    notifyListeners();
  }

  void next() {
    if (isLast) {
      finish();
      return;
    }
    index += 1;
    notifyListeners();
  }

  void back() {
    if (index == 0) return;
    index -= 1;
    notifyListeners();
  }

  /// Skip and Done. Marks the tour seen so it does not return on its own.
  Future<void> finish() async {
    visible = false;
    await _store.markWalkthroughSeen();
    notifyListeners();
  }

  void replay() {
    visible = true;
    index = 0;
    notifyListeners();
  }
}
