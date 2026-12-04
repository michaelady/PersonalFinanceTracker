import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zentho/data/repositories/finance_repository.dart';
import 'package:zentho/domain/models/models.dart';
import 'package:zentho/features/dashboard/dashboard_screen.dart';
import 'package:zentho/features/reports/reports_screen.dart';
import 'package:zentho/features/shell/app_shell.dart';
import 'package:zentho/widgets/money_text.dart';

class MemoryStoreRepo extends FinanceRepository {
  MemoryStoreRepo() : super(refreshRatesOnInit: false);

  late SpendCategory groceries;
  late SpendCategory salary;
  late Account checking;
  late HouseholdProfile you;

  Future<void> seedHousehold() async {
    you = HouseholdProfile.create('You');
    profiles = [you, HouseholdProfile.create('Partner')];
    settings = AppSettings(
      mainCurrency: 'USD',
      activeProfileId: you.id,
      onboardingComplete: true,
      showShared: true,
      showPrivate: true,
    );
    rates = const [
      CurrencyRate(code: 'USD', rateToMain: 1),
      CurrencyRate(code: 'EUR', rateToMain: 1.1),
    ];
    groceries = SpendCategory.create(
      name: 'Groceries',
      iconName: 'cart',
      colorHex: 1,
      isIncome: false,
      isSystem: true,
    );
    salary = SpendCategory.create(
      name: 'Salary',
      iconName: 'pay',
      colorHex: 1,
      isIncome: true,
      isSystem: true,
    );
    categories = [groceries, salary];
    checking = Account.create(
      name: 'Checking',
      type: AccountType.checking,
      currencyCode: 'USD',
      ownerProfileId: you.id,
      visibility: VisibilityScope.shared,
      openingBalance: 1000,
    );
    accounts = [checking];
    final now = DateTime.now();
    transactions = [
      MoneyTransaction.create(
        type: TransactionType.income,
        amount: 3000,
        currencyCode: 'USD',
        accountId: checking.id,
        categoryId: salary.id,
        ownerProfileId: you.id,
        visibility: VisibilityScope.shared,
        date: DateTime(now.year, now.month, 1),
      ),
      MoneyTransaction.create(
        type: TransactionType.expense,
        amount: 100,
        currencyCode: 'USD',
        accountId: checking.id,
        categoryId: groceries.id,
        ownerProfileId: you.id,
        visibility: VisibilityScope.shared,
        date: DateTime(now.year, now.month, 4),
        note: 'Market',
      ),
      MoneyTransaction.create(
        type: TransactionType.expense,
        amount: 50,
        currencyCode: 'EUR',
        accountId: checking.id,
        categoryId: groceries.id,
        ownerProfileId: you.id,
        visibility: VisibilityScope.private,
        date: DateTime(now.year, now.month, 5),
        note: 'Private shop',
      ),
    ];
    budgets = [
      BudgetCategory.create(
        categoryId: groceries.id,
        monthKey:
            '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}',
        allocated: 400,
        visibility: VisibilityScope.shared,
        ownerProfileId: you.id,
      ),
    ];
    goals = [
      SavingsGoal.create(
        name: 'Emergency fund',
        targetAmount: 1000,
        currentAmount: 250,
        currencyCode: 'USD',
        ownerProfileId: you.id,
        visibility: VisibilityScope.shared,
      ),
    ];
    loading = false;
    notifyListeners();
  }

  void seedPortfolio({
    required double shares,
    required double averageCostPerShare,
    required double quotePrice,
    double dividendAmount = 0,
  }) {
    final holding = InvestmentHolding.create(
      ticker: 'AAPL',
      displayName: 'Apple',
      shares: shares,
      averageCostPerShare: averageCostPerShare,
      currencyCode: 'USD',
      ownerProfileId: you.id,
      visibility: VisibilityScope.shared,
    );
    holdings = [holding];
    shareTransactions = [
      ShareTransaction.create(
        holdingId: holding.id,
        type: ShareTransactionType.buy,
        date: DateTime.utc(2026, 1, 1),
        shares: shares,
        pricePerShare: averageCostPerShare,
      ),
      if (dividendAmount != 0)
        ShareTransaction.create(
          holdingId: holding.id,
          type: ShareTransactionType.dividend,
          date: DateTime.utc(2026, 3, 1),
          amount: dividendAmount,
        ),
    ];
    quotes = {
      'AAPL': CachedQuote(
        symbol: 'AAPL',
        price: quotePrice,
        currency: 'USD',
        fetchedAt: DateTime.utc(2026, 9, 1),
        source: 'test',
      ),
    };
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('dashboard available-to-spend matches income minus expenses',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHousehold();

    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: const MaterialApp(home: AppShell()),
      ),
    );
    // First frame — must not be a 0→target tween leftover (live flicker).
    await tester.pump();

    expect(find.text('Available to spend'), findsOneWidget);
    // 3000 − 100 − 50 EUR×1.1 = 2845
    expect(repo.availableToSpend(), closeTo(2845, 0.01));

    final hero = tester.widget<MoneyText>(find.byType(MoneyText).first);
    expect(hero.amount, closeTo(repo.availableToSpend(), 0.01));
    expect(hero.amount, isNot(closeTo(0, 1)));
  });

  testWidgets('Home ATS matches Reports cash flow immediately after save',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHousehold();

    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: const MaterialApp(home: AppShell()),
      ),
    );
    await tester.pump();

    await repo.addTransaction(
      MoneyTransaction.create(
        type: TransactionType.expense,
        amount: 200,
        currencyCode: 'USD',
        accountId: repo.checking.id,
        categoryId: repo.groceries.id,
        ownerProfileId: repo.you.id,
        visibility: VisibilityScope.shared,
        date: DateTime.now(),
        note: 'Housing stand-in',
      ),
    );
    await tester.pump();

    final homeAts = tester.widget<MoneyText>(find.byType(MoneyText).first);
    expect(homeAts.amount, closeTo(repo.availableToSpend(), 0.01));

    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: const MaterialApp(home: ReportsScreen()),
      ),
    );
    await tester.pump();

    final cashFlow = tester
        .widgetList<MoneyText>(find.byType(MoneyText))
        .firstWhere((w) => w.emphasize);
    expect(cashFlow.amount, closeTo(homeAts.amount, 0.01));
    expect(cashFlow.amount, closeTo(repo.availableToSpend(), 0.01));
  });

  testWidgets('hiding private spend raises available to spend', (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHousehold();

    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: const MaterialApp(home: AppShell()),
      ),
    );
    await tester.pumpAndSettle();

    final withPrivate = repo.availableToSpend();
    await repo.setVisibilityFilters(showPrivate: false);
    await tester.pumpAndSettle();

    final sharedOnly = repo.availableToSpend();
    expect(sharedOnly, closeTo(withPrivate + 55, 0.01));
    expect(sharedOnly, closeTo(2900, 0.01));
  });

  testWidgets('goals screen shows progress toward the target', (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHousehold();

    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: const MaterialApp(home: AppShell()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Goals'));
    await tester.pumpAndSettle();

    expect(find.text('Emergency fund'), findsOneWidget);
    expect(repo.visibleGoals.single.progress, closeTo(0.25, 0.0001));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  testWidgets('reports cash flow is booked income minus booked spend',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHousehold();

    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: const MaterialApp(home: ReportsScreen()),
      ),
    );
    await tester.pump();

    expect(find.text('Spend by category'), findsOneWidget);
    expect(find.text('Groceries'), findsOneWidget);
    final cashFlow = tester
        .widgetList<MoneyText>(find.byType(MoneyText))
        .firstWhere((w) => w.emphasize);
    expect(cashFlow.amount, closeTo(repo.availableToSpend(), 0.01));
  });

  testWidgets('recent activity shows native currency and main equivalent',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHousehold();
    repo.settings = repo.settings.copyWith(mainCurrency: 'USD');

    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: const MaterialApp(home: AppShell()),
      ),
    );
    await tester.pump();

    final amounts = tester.widgetList<MoneyText>(find.byType(MoneyText)).toList();
    expect(amounts.any((w) => w.currencyCode == 'EUR'), isTrue);
    expect(
      amounts.any(
        (w) =>
            w.currencyCode == 'USD' &&
            w.signed &&
            (w.amount + 55).abs() < 0.01,
      ),
      isTrue,
    );
  });

  testWidgets('dashboard cash-flow labels are fully visible under the bars',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHousehold();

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

    expect(find.text('Income'), findsOneWidget);
    expect(find.text('Spend'), findsOneWidget);

    final chart = tester.widget<BarChart>(find.byType(BarChart));
    expect(chart.data.titlesData.leftTitles.sideTitles.showTitles, isTrue);
    expect(chart.data.gridData.show, isTrue);
    expect(
      chart.data.titlesData.bottomTitles.sideTitles.reservedSize,
      greaterThanOrEqualTo(36),
    );

    for (final label in ['Income', 'Spend']) {
      final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
      expect(
        paragraph.constraints.maxHeight,
        greaterThanOrEqualTo(20),
        reason: '$label was given too little vertical space',
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(paragraph.size.height, greaterThanOrEqualTo(16));
    }
  });

  testWidgets('Home investments card labels market, unrealized, and realized + dividends',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHousehold();
    repo.seedPortfolio(
      shares: 10,
      averageCostPerShare: 100,
      quotePrice: 150,
      dividendAmount: 25,
    );

    tester.view.physicalSize = const Size(400, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: const MaterialApp(home: Scaffold(body: DashboardScreen())),
      ),
    );
    await tester.pump();

    expect(find.text('1 holding'), findsOneWidget);
    expect(find.text('Market value'), findsOneWidget);
    expect(find.text('Unrealized'), findsOneWidget);
    expect(find.text('Realized + dividends'), findsOneWidget);
    expect(find.text('Day'), findsNothing);

    for (final label in ['Market value', 'Unrealized', 'Realized + dividends']) {
      final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
      expect(paragraph.didExceedMaxLines, isFalse, reason: '$label overflowed');
    }

    expect(repo.portfolio.marketMain, closeTo(1500, 0.01));
    expect(repo.portfolio.unrealizedPlMain, closeTo(500, 0.01));
    expect(
      repo.portfolio.realizedPlMain + repo.portfolio.dividendMain,
      closeTo(25, 0.01),
    );

    final sums = tester.widgetList<MoneyText>(find.byType(MoneyText)).toList();
    expect(
      sums.any((w) => !w.signed && (w.amount - 1500).abs() < 0.01),
      isTrue,
    );
    expect(
      sums.any((w) => w.signed && (w.amount - 500).abs() < 0.01),
      isTrue,
    );
    expect(
      sums.any((w) => w.signed && (w.amount - 25).abs() < 0.01),
      isTrue,
    );
  });

  testWidgets('Home investments empty state has no portfolio sum labels',
      (tester) async {
    final repo = MemoryStoreRepo();
    await repo.seedHousehold();

    tester.view.physicalSize = const Size(400, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider<FinanceRepository>.value(
        value: repo,
        child: const MaterialApp(home: Scaffold(body: DashboardScreen())),
      ),
    );
    await tester.pump();

    expect(find.text('Market value'), findsNothing);
    expect(find.text('Unrealized'), findsNothing);
    expect(find.text('Realized + dividends'), findsNothing);
    expect(
      find.textContaining('Add lots on the Invest tab'),
      findsOneWidget,
    );
  });
}
