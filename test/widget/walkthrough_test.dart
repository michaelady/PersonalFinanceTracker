import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zentho/app.dart';
import 'package:zentho/data/persistence/local_store.dart';
import 'package:zentho/data/repositories/finance_repository.dart';
import 'package:zentho/data/services/fx_rate_service.dart';
import 'package:zentho/domain/models/models.dart';
import 'package:zentho/features/walkthrough/walkthrough_steps.dart';

class _OfflineFx extends FxRateService {
  @override
  Future<FxRefreshResult> fetchRates({required String mainCurrency}) {
    return Future.error(StateError('offline'));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const steps = WalkthroughSteps.all;

  Future<FinanceRepository> freshRepo() async {
    SharedPreferences.setMockInitialValues({});
    final repo = FinanceRepository(
      refreshRatesOnInit: false,
      fxService: _OfflineFx(),
    );
    await repo.init();
    return repo;
  }

  Future<void> finishSetup(FinanceRepository repo) {
    return repo.completeOnboarding(
      mainCurrency: 'USD',
      primaryName: 'You',
      starterAccount: Account.create(
        name: 'Everyday checking',
        type: AccountType.checking,
        currencyCode: 'USD',
        ownerProfileId: 'pending',
        visibility: VisibilityScope.shared,
      ),
    );
  }

  Future<void> pumpApp(
    WidgetTester tester,
    FinanceRepository repo,
    Size size,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: const ZenthoApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> goToStep(WidgetTester tester, int index) async {
    for (var i = 0; i < index; i++) {
      await tester.tap(find.byKey(const Key('walkthrough-forward')));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('first entry shows the tour once, then Done keeps it dismissed', (
    tester,
  ) async {
    final repo = await freshRepo();
    await finishSetup(repo);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(LocalStore.walkthroughPendingKey), isTrue);
    expect(
      prefs.getString('zentho_finance_snapshot_v1'),
      isNot(contains('walkthrough')),
    );

    await pumpApp(tester, repo, const Size(400, 800));

    expect(find.byKey(const Key('walkthrough-overlay')), findsOneWidget);
    expect(find.text('1/${steps.length}'), findsOneWidget);
    expect(find.text(steps.first.title), findsWidgets);
    expect(
      find.bySemanticsLabel('Walkthrough spotlight, step 1 of ${steps.length}'),
      findsOneWidget,
    );

    await goToStep(tester, steps.length - 1);
    expect(find.text('${steps.length}/${steps.length}'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);

    await tester.tap(find.byKey(const Key('walkthrough-forward')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('walkthrough-overlay')), findsNothing);
    expect(prefs.getBool(LocalStore.walkthroughSeenKey), isTrue);
    expect(prefs.getBool(LocalStore.walkthroughPendingKey), isFalse);

    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, repo, const Size(400, 800));
    expect(find.byKey(const Key('walkthrough-overlay')), findsNothing);
  });

  testWidgets('Skip marks the tour seen', (tester) async {
    final repo = await freshRepo();
    await finishSetup(repo);
    await pumpApp(tester, repo, const Size(400, 800));

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('walkthrough-overlay')), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(LocalStore.walkthroughSeenKey), isTrue);

    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, repo, const Size(400, 800));
    expect(find.byKey(const Key('walkthrough-overlay')), findsNothing);
  });

  testWidgets('an upgraded ledger does not force the tour', (tester) async {
    final repo = await freshRepo();
    await finishSetup(repo);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(LocalStore.walkthroughSeenKey);
    await prefs.remove(LocalStore.walkthroughPendingKey);

    final upgraded = FinanceRepository(
      refreshRatesOnInit: false,
      fxService: _OfflineFx(),
    );
    await upgraded.init();
    expect(prefs.getBool(LocalStore.walkthroughSeenKey), isTrue);

    await pumpApp(tester, upgraded, const Size(400, 800));
    expect(find.byKey(const Key('walkthrough-overlay')), findsNothing);
    expect(find.text('Replay walkthrough'), findsNothing);
  });

  testWidgets('Replay walkthrough from Settings shows the tour again', (
    tester,
  ) async {
    final repo = await freshRepo();
    await finishSetup(repo);
    await pumpApp(tester, repo, const Size(1100, 1600));
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final replay = find.byKey(const Key('replay-walkthrough'));
    await tester.scrollUntilVisible(
      replay,
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    final overflow = tester.getCenter(replay).dy - 700;
    if (overflow > 0) {
      await tester.drag(find.byType(Scrollable).first, Offset(0, -overflow));
      await tester.pumpAndSettle();
    }
    await tester.tap(replay);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('walkthrough-overlay')), findsOneWidget);
    expect(find.text('1/${steps.length}'), findsOneWidget);

    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('1/${steps.length}'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('2/${steps.length}'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('walkthrough-overlay')), findsNothing);
  });

  testWidgets('phone Accounts step is a card and does not overflow', (
    tester,
  ) async {
    final repo = await freshRepo();
    await finishSetup(repo);
    await pumpApp(tester, repo, const Size(400, 800));

    final accounts = steps.indexWhere((s) => s.title == 'Accounts');
    await goToStep(tester, accounts);

    expect(find.text('Accounts'), findsWidgets);
    expect(
      find.textContaining('On a phone, open it from Settings.'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Walkthrough card, step ${accounts + 1} of ${steps.length}',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide layout spotlights Accounts without overflow', (
    tester,
  ) async {
    final repo = await freshRepo();
    await finishSetup(repo);
    await pumpApp(tester, repo, const Size(1400, 900));

    final accounts = steps.indexWhere((s) => s.title == 'Accounts');
    await goToStep(tester, accounts);

    expect(find.widgetWithText(TextButton, 'Accounts'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Walkthrough spotlight, step ${accounts + 1} of ${steps.length}',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('landscape and large text do not overflow the tour', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(() {
      tester.platformDispatcher.textScaleFactorTestValue = 1.0;
    });
    final repo = await freshRepo();
    await finishSetup(repo);
    await pumpApp(tester, repo, const Size(700, 320));

    expect(find.byKey(const Key('walkthrough-overlay')), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await goToStep(tester, steps.length - 1);
    expect(find.text('Done'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
