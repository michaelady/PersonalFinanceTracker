import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zentho/app.dart';
import 'package:zentho/data/persistence/local_store.dart';
import 'package:zentho/data/repositories/finance_repository.dart';
import 'package:zentho/data/services/fx_rate_service.dart';
import 'package:zentho/domain/models/models.dart';
import 'package:zentho/features/rating/play_store_listing.dart';
import 'package:zentho/features/rating/rating_copy.dart';
import 'package:zentho/features/rating/rating_prompt_controller.dart';
import 'package:zentho/features/rating/rating_prompt_dialog.dart';
import 'package:zentho/features/rating/rating_prompt_store.dart';
import 'package:zentho/features/settings/settings_screen.dart';
import 'package:zentho/features/walkthrough/walkthrough_controller.dart';

class _OfflineFx extends FxRateService {
  @override
  Future<FxRefreshResult> fetchRates({required String mainCurrency}) {
    return Future.error(StateError('offline'));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<FinanceRepository> readyRepo({
    Map<String, Object> prefs = const {},
    int transactions = 0,
  }) async {
    SharedPreferences.setMockInitialValues({
      LocalStore.walkthroughSeenKey: true,
      ...prefs,
    });
    final repo = FinanceRepository(
      refreshRatesOnInit: false,
      fxService: _OfflineFx(),
    );
    await repo.init();
    await repo.completeOnboarding(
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
    await LocalStore().markWalkthroughSeen();
    final account = repo.accounts.first;
    final profile = repo.profiles.first;
    for (var i = 0; i < transactions; i++) {
      await repo.addTransaction(
        MoneyTransaction.create(
          type: TransactionType.expense,
          amount: 4 + i.toDouble(),
          currencyCode: 'USD',
          accountId: account.id,
          date: DateTime(2026, 12, 1 + i),
          ownerProfileId: profile.id,
          visibility: VisibilityScope.shared,
        ),
      );
    }
    return repo;
  }

  Future<void> pumpApp(
    WidgetTester tester,
    FinanceRepository repo, {
    RatingPromptController? rating,
  }) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: ZenthoApp(
          ratingPromptController:
              rating ?? RatingPromptController(promptOnThisPlatform: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('dialog copy is neutral and has no star rating', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showRatingPromptDialog(context),
            child: const Text('Show'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rating-prompt-dialog')), findsOneWidget);
    expect(find.text(RatingCopy.dialogTitle), findsOneWidget);
    expect(find.text(RatingCopy.dialogBody), findsOneWidget);
    expect(find.text(RatingCopy.openStore), findsOneWidget);
    expect(find.text(RatingCopy.later), findsOneWidget);
    expect(find.text(RatingCopy.noThanks), findsOneWidget);
    expect(find.byIcon(Icons.star), findsNothing);
    expect(find.byIcon(Icons.star_rounded), findsNothing);
    expect(find.textContaining('5-star'), findsNothing);
    expect(find.textContaining('Do you like'), findsNothing);
  });

  testWidgets('Settings shows Rate & Feedback', (tester) async {
    final repo = await readyRepo();
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<FinanceRepository>.value(value: repo),
          ChangeNotifierProvider(create: (_) => WalkthroughController()),
          ChangeNotifierProvider(
            create: (_) => RatingPromptController(
              promptOnThisPlatform: true,
              listing: PlayStoreListing(
                isWeb: true,
                canLaunch: (_) async => true,
                launch: (uri, {mode = LaunchMode.platformDefault}) async =>
                    true,
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('rate-and-feedback')),
      400,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text(RatingCopy.settingsTitle), findsOneWidget);
    expect(find.text(RatingCopy.settingsSubtitle), findsOneWidget);

    await tester.tap(find.byKey(const Key('rate-and-feedback')));
    await tester.pumpAndSettle();
    expect((await RatingPromptStore().load()).openedStore, isTrue);
  });

  testWidgets('prompt stays hidden before meaningful usage', (tester) async {
    final repo = await readyRepo();
    await pumpApp(tester, repo);
    expect(find.byKey(const Key('rating-prompt-dialog')), findsNothing);
  });

  testWidgets('prompt appears after three sessions on Android', (tester) async {
    final repo = await readyRepo(prefs: {RatingPromptStore.sessionCountKey: 2});
    await pumpApp(tester, repo);
    expect(find.byKey(const Key('rating-prompt-dialog')), findsOneWidget);
    expect(find.text(RatingCopy.dialogBody), findsOneWidget);
  });

  testWidgets('prompt appears after three saved transactions', (tester) async {
    final repo = await readyRepo(transactions: 3);
    await pumpApp(tester, repo);
    expect(find.byKey(const Key('rating-prompt-dialog')), findsOneWidget);
  });

  testWidgets('prompt does not appear when this platform is not Android', (
    tester,
  ) async {
    final repo = await readyRepo(prefs: {RatingPromptStore.sessionCountKey: 5});
    await pumpApp(
      tester,
      repo,
      rating: RatingPromptController(promptOnThisPlatform: false),
    );
    expect(find.byKey(const Key('rating-prompt-dialog')), findsNothing);
  });

  testWidgets('Later stores a cooldown and hides the prompt', (tester) async {
    final now = DateTime.utc(2026, 12, 26, 15);
    final repo = await readyRepo(prefs: {RatingPromptStore.sessionCountKey: 2});
    await pumpApp(
      tester,
      repo,
      rating: RatingPromptController(
        promptOnThisPlatform: true,
        clock: () => now,
      ),
    );
    await tester.tap(find.byKey(const Key('rating-prompt-later')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rating-prompt-dialog')), findsNothing);
    final state = await RatingPromptStore().load();
    expect(state.laterUntil, now.add(const Duration(days: 7)));
    expect(state.neverAsk, isFalse);
  });

  testWidgets('No thanks never shows the automatic prompt again', (
    tester,
  ) async {
    final repo = await readyRepo(prefs: {RatingPromptStore.sessionCountKey: 2});
    await pumpApp(tester, repo);
    await tester.tap(find.byKey(const Key('rating-prompt-no-thanks')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rating-prompt-dialog')), findsNothing);
    final state = await RatingPromptStore().load();
    expect(state.neverAsk, isTrue);

    await pumpApp(
      tester,
      repo,
      rating: RatingPromptController(promptOnThisPlatform: true),
    );
    expect(find.byKey(const Key('rating-prompt-dialog')), findsNothing);
  });

  testWidgets('opening the store from the prompt never asks again', (
    tester,
  ) async {
    var opened = 0;
    final repo = await readyRepo(prefs: {RatingPromptStore.sessionCountKey: 2});
    await pumpApp(
      tester,
      repo,
      rating: RatingPromptController(
        promptOnThisPlatform: true,
        listing: PlayStoreListing(
          isWeb: false,
          platform: TargetPlatform.android,
          canLaunch: (_) async => true,
          launch: (uri, {mode = LaunchMode.platformDefault}) async {
            opened += 1;
            return true;
          },
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('rating-prompt-open-store')));
    await tester.pumpAndSettle();

    expect(opened, 1);
    expect(find.byKey(const Key('rating-prompt-dialog')), findsNothing);
    expect((await RatingPromptStore().load()).openedStore, isTrue);
  });

  testWidgets('walkthrough keeps the rating prompt from appearing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      LocalStore.walkthroughPendingKey: true,
      RatingPromptStore.sessionCountKey: 5,
    });
    final repo = FinanceRepository(
      refreshRatesOnInit: false,
      fxService: _OfflineFx(),
    );
    await repo.init();
    await repo.completeOnboarding(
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

    await pumpApp(tester, repo);
    expect(find.byKey(const Key('walkthrough-overlay')), findsOneWidget);
    expect(find.byKey(const Key('rating-prompt-dialog')), findsNothing);
  });

  testWidgets('dismissing the dialog counts as Later', (tester) async {
    final now = DateTime.utc(2026, 12, 26, 18);
    final repo = await readyRepo(
      prefs: {RatingPromptStore.sessionCountKey: 2},
    );
    await pumpApp(
      tester,
      repo,
      rating: RatingPromptController(
        promptOnThisPlatform: true,
        clock: () => now,
      ),
    );
    expect(find.byKey(const Key('rating-prompt-dialog')), findsOneWidget);

    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rating-prompt-dialog')), findsNothing);
    expect(
      (await RatingPromptStore().load()).laterUntil,
      now.add(const Duration(days: 7)),
    );
  });
}
