import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zentho/data/repositories/finance_repository.dart';
import 'package:zentho/data/services/quote_client.dart';
import 'package:zentho/domain/models/models.dart';
import 'package:zentho/domain/services/portfolio_math.dart';
import 'package:zentho/features/investments/investments_screen.dart';
import 'package:zentho/features/shell/app_shell.dart';
import 'package:zentho/theme/zentho_colors.dart';
import 'package:zentho/widgets/money_text.dart';

class _NoNetworkQuoteClient implements QuoteClient {
  @override
  Future<QuoteBundle> fetchChart(
    String symbol, {
    QuoteHistoryRange range = QuoteHistoryRange.oneMonth,
  }) {
    throw StateError('network should not be used in this test');
  }

  @override
  Future<List<TickerSearchResult>> search(String query) async => const [];
}

class MemoryStoreRepo extends FinanceRepository {
  MemoryStoreRepo()
      : super(
          refreshRatesOnInit: false,
          quoteClient: _NoNetworkQuoteClient(),
        );

  late HouseholdProfile you;
  late InvestmentHolding apple;
  late InvestmentHolding microsoft;
  final refreshForceFlags = <bool>[];

  @override
  Future<void> refreshQuotes({
    Iterable<String>? symbols,
    QuoteHistoryRange range = QuoteHistoryRange.oneMonth,
    bool force = false,
  }) async {
    refreshForceFlags.add(force);
  }

  Future<void> seedHoldings({
    bool withHistory = true,
    bool withQuotes = true,
    double? previousClose,
  }) async {
    you = HouseholdProfile.create('You');
    profiles = [you];
    settings = AppSettings(
      mainCurrency: 'USD',
      activeProfileId: you.id,
      onboardingComplete: true,
    );
    rates = const [CurrencyRate(code: 'USD', rateToMain: 1)];
    apple = InvestmentHolding.create(
      ticker: 'AAPL',
      displayName: 'Apple',
      shares: 2,
      averageCostPerShare: 100,
      currencyCode: 'USD',
      ownerProfileId: you.id,
      visibility: VisibilityScope.shared,
    );
    microsoft = InvestmentHolding.create(
      ticker: 'MSFT',
      displayName: 'Microsoft',
      shares: 1,
      averageCostPerShare: 50,
      currencyCode: 'USD',
      ownerProfileId: you.id,
      visibility: VisibilityScope.shared,
    );
    holdings = [apple, microsoft];
    if (!withQuotes) {
      quotes = {};
      loading = false;
      notifyListeners();
      return;
    }
    final now = DateTime.now().toUtc();
    quotes = {
      'AAPL': CachedQuote(
        symbol: 'AAPL',
        price: 120,
        currency: 'USD',
        fetchedAt: now,
        source: 'test',
        previousClose: previousClose,
        history: withHistory
            ? {
                '1mo': [
                  PricePoint(date: DateTime.utc(2026, 8, 1), close: 100),
                  PricePoint(date: DateTime.utc(2026, 8, 2), close: 110),
                  PricePoint(date: DateTime.utc(2026, 8, 3), close: 120),
                ],
              }
            : const {},
        historyFetchedAt: {'1mo': now},
      ),
      'MSFT': CachedQuote(
        symbol: 'MSFT',
        price: 80,
        currency: 'USD',
        fetchedAt: now,
        source: 'test',
        previousClose: previousClose,
        history: withHistory
            ? {
                '1mo': [
                  PricePoint(date: DateTime.utc(2026, 8, 1), close: 50),
                  PricePoint(date: DateTime.utc(2026, 8, 2), close: 50),
                  PricePoint(date: DateTime.utc(2026, 8, 3), close: 80),
                ],
              }
            : const {},
        historyFetchedAt: {'1mo': now},
      ),
    };
    loading = false;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpInvestments(WidgetTester tester, MemoryStoreRepo repo) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: const MaterialApp(home: Scaffold(body: InvestmentsScreen())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> expandHoldings(WidgetTester tester) async {
    final toggle = find.byKey(const Key('toggle-holdings'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
  }

  double latestChartValue(WidgetTester tester) {
    return tester
        .widget<MoneyText>(find.byKey(const Key('chart-latest')))
        .amount;
  }

  String? dropdownValue(WidgetTester tester) {
    return tester
        .widget<DropdownButton<String?>>(
          find.byKey(const Key('chart-holding-dropdown')),
        )
        .value;
  }

  testWidgets('defaults to the full-portfolio series', (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();
    await pumpInvestments(tester, repo);

    expect(find.text('1M'), findsOneWidget);
    expect(find.text('3M'), findsOneWidget);
    expect(find.text('1Y'), findsOneWidget);
    expect(find.text('Whole portfolio market value'), findsOneWidget);
    expect(find.byKey(const Key('performance-chart')), findsOneWidget);
    expect(dropdownValue(tester), isNull);
    expect(latestChartValue(tester), closeTo(320, 0.01));
    expect(find.text('Edit holding'), findsNothing);
  });

  testWidgets('tapping a holding plots that position instead of opening edit',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();
    await pumpInvestments(tester, repo);
    await expandHoldings(tester);

    await tester.ensureVisible(find.byKey(ValueKey('holding-${repo.apple.id}')));
    await tester.tap(find.byKey(ValueKey('holding-${repo.apple.id}')));
    await tester.pumpAndSettle();

    expect(find.text('Edit holding'), findsNothing);
    expect(dropdownValue(tester), repo.apple.id);
    expect(find.text('Apple · AAPL'), findsOneWidget);
    expect(latestChartValue(tester), closeTo(240, 0.01));
    expect(find.byKey(const Key('chart-show-portfolio')), findsOneWidget);
  });

  testWidgets('tapping the same holding again returns to the portfolio chart',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();
    await pumpInvestments(tester, repo);
    await expandHoldings(tester);

    final appleTile = find.byKey(ValueKey('holding-${repo.apple.id}'));
    await tester.ensureVisible(appleTile);
    await tester.tap(appleTile);
    await tester.pumpAndSettle();
    expect(latestChartValue(tester), closeTo(240, 0.01));

    await tester.ensureVisible(appleTile);
    await tester.tap(appleTile);
    await tester.pumpAndSettle();

    expect(dropdownValue(tester), isNull);
    expect(find.text('Whole portfolio market value'), findsOneWidget);
    expect(latestChartValue(tester), closeTo(320, 0.01));
  });

  testWidgets('Portfolio control restores the full-book series', (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();
    await pumpInvestments(tester, repo);
    await expandHoldings(tester);

    await tester.ensureVisible(find.byKey(ValueKey('holding-${repo.apple.id}')));
    await tester.tap(find.byKey(ValueKey('holding-${repo.apple.id}')));
    await tester.pumpAndSettle();
    expect(latestChartValue(tester), closeTo(240, 0.01));

    await tester.tap(find.byKey(const Key('chart-show-portfolio')));
    await tester.pumpAndSettle();

    expect(dropdownValue(tester), isNull);
    expect(latestChartValue(tester), closeTo(320, 0.01));
  });

  testWidgets('allocation, holdings, and transactions details start collapsed',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();
    final tx = ShareTransaction.create(
      holdingId: repo.apple.id,
      type: ShareTransactionType.buy,
      date: DateTime.utc(2026, 1, 1),
      shares: 2,
      pricePerShare: 100,
    );
    repo.shareTransactions = [tx];
    repo.notifyListeners();
    await pumpInvestments(tester, repo);

    expect(find.byKey(const Key('toggle-allocation')), findsOneWidget);
    expect(find.byKey(const Key('toggle-holdings')), findsOneWidget);
    expect(find.byKey(const Key('toggle-transactions')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('allocation-toggle-label'))).data,
      'Show',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('holdings-toggle-label'))).data,
      'Show',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const Key('transactions-toggle-label')))
          .data,
      'Show',
    );
    expect(find.byKey(ValueKey('allocation-${repo.apple.id}')), findsNothing);
    expect(
      find.byKey(ValueKey('allocation-${repo.microsoft.id}')),
      findsNothing,
    );
    expect(find.byKey(ValueKey('share-tx-${tx.id}')), findsNothing);
    expect(find.byKey(ValueKey('holding-${repo.apple.id}')), findsNothing);
    expect(find.byKey(ValueKey('holding-${repo.microsoft.id}')), findsNothing);
  });

  testWidgets(
      'allocation, holdings, and transactions expand and collapse from the section button',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();
    final tx = ShareTransaction.create(
      holdingId: repo.apple.id,
      type: ShareTransactionType.buy,
      date: DateTime.utc(2026, 1, 1),
      shares: 2,
      pricePerShare: 100,
    );
    repo.shareTransactions = [tx];
    repo.notifyListeners();
    await pumpInvestments(tester, repo);

    await tester.ensureVisible(find.byKey(const Key('toggle-allocation')));
    await tester.tap(find.byKey(const Key('toggle-allocation')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('allocation-toggle-label'))).data,
      'Hide',
    );
    expect(find.byKey(ValueKey('allocation-${repo.apple.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('holding-${repo.apple.id}')), findsNothing);
    expect(find.byKey(ValueKey('share-tx-${tx.id}')), findsNothing);

    await expandHoldings(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('holdings-toggle-label'))).data,
      'Hide',
    );
    expect(find.byKey(ValueKey('holding-${repo.apple.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('holding-${repo.microsoft.id}')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('toggle-transactions')));
    await tester.tap(find.byKey(const Key('toggle-transactions')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(find.byKey(const Key('transactions-toggle-label')))
          .data,
      'Hide',
    );
    expect(find.byKey(ValueKey('share-tx-${tx.id}')), findsOneWidget);

    await tester.tap(find.byKey(const Key('toggle-allocation')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('allocation-toggle-label'))).data,
      'Show',
    );
    expect(find.byKey(ValueKey('allocation-${repo.apple.id}')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('toggle-holdings')));
    await tester.tap(find.byKey(const Key('toggle-holdings')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('holdings-toggle-label'))).data,
      'Show',
    );
    expect(find.byKey(ValueKey('holding-${repo.apple.id}')), findsNothing);

    await tester.tap(find.byKey(const Key('toggle-transactions')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const Key('transactions-toggle-label')))
          .data,
      'Show',
    );
    expect(find.byKey(ValueKey('share-tx-${tx.id}')), findsNothing);
  });

  testWidgets('allocation row can select the same holding series',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();
    await pumpInvestments(tester, repo);

    await tester.ensureVisible(find.byKey(const Key('toggle-allocation')));
    await tester.tap(find.byKey(const Key('toggle-allocation')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(ValueKey('allocation-${repo.microsoft.id}')),
    );
    await tester.tap(find.byKey(ValueKey('allocation-${repo.microsoft.id}')));
    await tester.pumpAndSettle();

    expect(dropdownValue(tester), repo.microsoft.id);
    expect(latestChartValue(tester), closeTo(80, 0.01));
  });

  testWidgets('edit icon still opens the holding editor', (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();
    await pumpInvestments(tester, repo);
    await expandHoldings(tester);

    await tester.ensureVisible(
      find.byKey(ValueKey('edit-holding-${repo.apple.id}')),
    );
    await tester.tap(find.byKey(ValueKey('edit-holding-${repo.apple.id}')));
    await tester.pumpAndSettle();

    expect(find.text('Edit holding'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(dropdownValue(tester), isNull);
    expect(latestChartValue(tester), closeTo(320, 0.01));
  });

  testWidgets('long-press still opens the holding editor', (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();
    await pumpInvestments(tester, repo);
    await expandHoldings(tester);

    await tester.ensureVisible(find.byKey(ValueKey('holding-${repo.apple.id}')));
    await tester.longPress(find.byKey(ValueKey('holding-${repo.apple.id}')));
    await tester.pumpAndSettle();

    expect(find.text('Edit holding'), findsOneWidget);
    expect(dropdownValue(tester), isNull);
  });

  testWidgets('empty history shows an empty state instead of a chart',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings(withHistory: false);
    await pumpInvestments(tester, repo);

    expect(find.byKey(const Key('performance-empty')), findsOneWidget);
    expect(find.byKey(const Key('performance-chart')), findsNothing);
    expect(
      find.text(performanceEmptyCopy(hasLastPrice: true)),
      findsOneWidget,
    );
    expect(
      find.text('No history yet for this range. Pull to refresh when online.'),
      findsNothing,
    );
  });

  testWidgets('empty history without a quote still mentions refresh when online',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings(withHistory: false, withQuotes: false);
    await pumpInvestments(tester, repo);

    expect(find.byKey(const Key('performance-empty')), findsOneWidget);
    expect(
      find.text(performanceEmptyCopy(hasLastPrice: false)),
      findsOneWidget,
    );
  });

  testWidgets('previous close vs last price plots instead of a blank chart',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings(withHistory: false, previousClose: 100);
    await pumpInvestments(tester, repo);

    expect(find.byKey(const Key('performance-chart')), findsOneWidget);
    expect(find.byKey(const Key('performance-empty')), findsNothing);
    expect(
      find.byKey(const Key('chart-fallback-caption')),
      findsOneWidget,
    );
    expect(
      find.text(performanceTwoPointCaption(QuoteHistoryRange.oneMonth)),
      findsOneWidget,
    );
    expect(latestChartValue(tester), closeTo(320, 0.01));
  });

  testWidgets('portfolio Day is red when last is below previous close',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings(withHistory: false);
    final now = DateTime.now().toUtc();
    repo.quotes = {
      'AAPL': CachedQuote(
        symbol: 'AAPL',
        price: 90,
        currency: 'USD',
        fetchedAt: now,
        source: 'test',
        previousClose: 100,
        changePercent: -10,
      ),
      'MSFT': CachedQuote(
        symbol: 'MSFT',
        price: 80,
        currency: 'USD',
        fetchedAt: now,
        source: 'test',
        previousClose: 90,
        changePercent: -11.111,
      ),
    };
    repo.notifyListeners();
    await pumpInvestments(tester, repo);

    final day = tester.widget<MoneyText>(
      find.descendant(
        of: find.byKey(const Key('portfolio-day-change')),
        matching: find.byType(MoneyText),
      ),
    );
    // 2*(90-100) + 1*(80-90) = -30; unrealized stays positive vs cost.
    expect(day.amount, closeTo(-30, 0.0001));
    expect(day.amount, isNegative);
    expect(day.signed, isTrue);
    expect(find.byKey(const Key('portfolio-day-change')), findsOneWidget);
    final dayText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('portfolio-day-change')),
        matching: find.byType(Text),
      ).last,
    );
    expect(dayText.data, contains('−'));
    expect(dayText.style?.color, ZenthoColors.coral);
  });

  testWidgets('portfolio card never names quote vendors, even with mixed sources',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings(withHistory: false);
    final now = DateTime.now().toUtc();
    repo.quotes = {
      'AAPL': CachedQuote(
        symbol: 'AAPL',
        price: 90,
        currency: 'USD',
        fetchedAt: now,
        source: 'yahoo',
        previousClose: 100,
        changePercent: -10,
      ),
      'MSFT': CachedQuote(
        symbol: 'MSFT',
        price: 80,
        currency: 'USD',
        fetchedAt: now.subtract(const Duration(seconds: 1)),
        source: 'finnhub',
        previousClose: 90,
        changePercent: -11.111,
      ),
    };
    repo.notifyListeners();
    await pumpInvestments(tester, repo);
    expect(find.textContaining('Last price'), findsOneWidget);
    expect(find.textContaining('mixed sources'), findsNothing);
    expect(find.textContaining('Finnhub'), findsNothing);
    expect(find.textContaining('Yahoo Finance'), findsNothing);
    expect(find.textContaining('CORS'), findsNothing);
  });

  testWidgets('holding summary shows Day and Lifetime performance',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings(previousClose: 100);
    await pumpInvestments(tester, repo);

    expect(
      find.byKey(ValueKey('holding-day-${repo.apple.id}')),
      findsNothing,
    );

    await expandHoldings(tester);
    expect(
      find.byKey(ValueKey('holding-day-${repo.apple.id}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('holding-lifetime-${repo.apple.id}')),
      findsOneWidget,
    );
    expect(find.textContaining('Lifetime'), findsWidgets);
    expect(
      find.byKey(ValueKey('allocation-perf-${repo.apple.id}')),
      findsNothing,
    );

    await tester.ensureVisible(find.byKey(const Key('toggle-allocation')));
    await tester.tap(find.byKey(const Key('toggle-allocation')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('allocation-perf-${repo.apple.id}')),
      findsOneWidget,
    );
  });

  test('performance empty copy does not say offline when a last price exists',
      () {
    expect(
      performanceEmptyCopy(hasLastPrice: true),
      'No daily history for this range. Last price is still shown above.',
    );
    expect(
      performanceEmptyCopy(hasLastPrice: true).contains('Pull to refresh'),
      isFalse,
    );
    expect(
      performanceEmptyCopy(hasLastPrice: false),
      contains('Pull to refresh when online'),
    );
  });

  testWidgets('portfolio card force-refreshes when last quotes are older than 5 minutes',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();
    final stale = DateTime.now().toUtc().subtract(const Duration(minutes: 6));
    repo.quotes = {
      for (final e in repo.quotes.entries)
        e.key: e.value.copyWith(fetchedAt: stale),
    };
    repo.notifyListeners();
    await pumpInvestments(tester, repo);

    expect(repo.refreshForceFlags, [true]);
    expect(find.byKey(const Key('toggle-allocation')), findsOneWidget);
    expect(find.byKey(ValueKey('allocation-${repo.apple.id}')), findsNothing);
  });

  testWidgets('portfolio card does not auto-refresh fresh quotes or spam resume',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();
    await pumpInvestments(tester, repo);
    expect(repo.refreshForceFlags, isEmpty);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repo.refreshForceFlags, isEmpty);

    final stale = DateTime.now().toUtc().subtract(const Duration(minutes: 6));
    repo.quotes = {
      for (final e in repo.quotes.entries)
        e.key: e.value.copyWith(fetchedAt: stale),
    };
    repo.quotesRefreshing = true;
    repo.notifyListeners();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repo.refreshForceFlags, isEmpty);

    repo.quotesRefreshing = false;
    repo.notifyListeners();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repo.refreshForceFlags, [true]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repo.refreshForceFlags, [true]);
  });

  testWidgets(
      'Invest + Holding FAB stays present and does not overlap Show/Hide controls',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();

    tester.view.physicalSize = const Size(800, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: MaterialApp(
          home: Scaffold(
            appBar: AppBar(title: const Text('Zentho')),
            body: const InvestmentsScreen(),
            floatingActionButton: FloatingActionButton.extended(
              key: const Key('add-holding-fab'),
              onPressed: () {},
              backgroundColor: ZenthoColors.tealDeep,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Holding'),
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: 5,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.swap_horiz_outlined),
                  label: 'Activity',
                ),
                NavigationDestination(
                  icon: Icon(Icons.insights_outlined),
                  label: 'Reports',
                ),
                NavigationDestination(
                  icon: Icon(Icons.pie_chart_outline),
                  label: 'Budgets',
                ),
                NavigationDestination(
                  icon: Icon(Icons.flag_outlined),
                  label: 'Goals',
                ),
                NavigationDestination(
                  icon: Icon(Icons.show_chart_outlined),
                  label: 'Invest',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final fab = find.byKey(const Key('add-holding-fab'));
    expect(fab, findsOneWidget);
    expect(find.widgetWithText(FloatingActionButton, 'Holding'), findsOneWidget);
    expect(find.text('Investments'), findsOneWidget);
    expect(find.byKey(ValueKey('holding-${repo.apple.id}')), findsNothing);

    final list = find.descendant(
      of: find.byType(InvestmentsScreen),
      matching: find.byType(Scrollable),
    );
    final fabRect = tester.getRect(fab);

    Future<void> expectToggleClearOfFab(Key key) async {
      await tester.scrollUntilVisible(find.byKey(key), 240, scrollable: list);
      final toggle = find.byKey(key);
      expect(toggle, findsOneWidget);
      await Scrollable.ensureVisible(
        tester.element(toggle),
        alignment: 1,
        duration: Duration.zero,
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(toggle).overlaps(fabRect),
        isFalse,
        reason: '$key overlaps the + Holding FAB',
      );
    }

    await expectToggleClearOfFab(const Key('toggle-allocation'));
    await expectToggleClearOfFab(const Key('toggle-holdings'));
    await expectToggleClearOfFab(const Key('toggle-transactions'));

    await tester.scrollUntilVisible(
      find.byKey(const Key('toggle-holdings')),
      -240,
      scrollable: list,
    );
    await tester.tap(find.byKey(const Key('toggle-holdings')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('holding-${repo.apple.id}')), findsOneWidget);

    await expectToggleClearOfFab(const Key('toggle-holdings'));
    await expectToggleClearOfFab(const Key('toggle-transactions'));
  });

  testWidgets('AppShell Invest tab shows the + Holding FAB', (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHoldings();

    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: const MaterialApp(home: AppShell()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('Invest'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('add-holding-fab')), findsOneWidget);
    expect(find.widgetWithText(FloatingActionButton, 'Holding'), findsOneWidget);
    expect(find.text('Investments'), findsOneWidget);
  });
}
