import 'package:flutter_test/flutter_test.dart';
import 'package:zentho/domain/models/models.dart';
import 'package:zentho/domain/services/money_math.dart';
import 'package:zentho/domain/services/portfolio_math.dart';
import 'package:zentho/domain/services/supported_currencies.dart';

void main() {
  final usdRates = [
    for (final code in SupportedCurrencies.codes)
      CurrencyRate(
        code: code,
        rateToMain: SupportedCurrencies.usdDefaults[code]!,
      ),
  ];

  test('typed amounts accept dot, comma, thousands, empty, and signs', () {
    expect(MoneyMath.parseUserAmount(''), isNull);
    expect(MoneyMath.parseUserAmount('   '), isNull);
    expect(MoneyMath.parseUserAmount('12.50'), 12.50);
    expect(MoneyMath.parseUserAmount('12,50'), 12.50);
    expect(MoneyMath.parseUserAmount('12,5'), 12.5);
    expect(MoneyMath.parseUserAmount('1,234.56'), 1234.56);
    expect(MoneyMath.parseUserAmount('1.234,56'), 1234.56);
    expect(MoneyMath.parseUserAmount('1,234'), 1234);
    expect(MoneyMath.parseUserAmount("1'234.50"), 1234.50);
    expect(MoneyMath.parseUserAmount('-12,50'), -12.50);
    expect(MoneyMath.parseUserAmount('0'), 0);
    expect(MoneyMath.parseUserAmount('1.234'), 1.234);
    expect(MoneyMath.parseUserAmount('1000000000000.25'), 1000000000000.25);
  });

  test('EUR to USD uses the offline cross rate and rounds to cents', () {
    // 10 EUR * 1.151393 = 11.51393 → 11.51 USD
    expect(
      MoneyMath.toMain(
        amount: 10,
        currencyCode: 'EUR',
        mainCurrency: 'USD',
        rates: usdRates,
      ),
      11.51,
    );
    // 100 JPY * 0.006315 = 0.6315 → 0.63 USD
    expect(
      MoneyMath.toMain(
        amount: 100,
        currencyCode: 'JPY',
        mainCurrency: 'USD',
        rates: usdRates,
      ),
      0.63,
    );
    // JPY minor unit is 0: 10.5 JPY rounds to 11, then stays in JPY math via roundToMinorUnits
    expect(MoneyMath.roundToMinorUnits(10.5, 'JPY'), 11);
    expect(MoneyMath.roundToMinorUnits(10.4, 'JPY'), 10);
    expect(MoneyMath.roundToMinorUnits(1.005, 'USD'), 1.01);
    expect(MoneyMath.roundToMinorUnits(-1.235, 'USD'), -1.24);
  });

  test('net worth sums converted balances and ignores archived accounts', () {
    final checking = Account.create(
      name: 'Checking',
      type: AccountType.checking,
      currencyCode: 'USD',
      ownerProfileId: 'you',
      visibility: VisibilityScope.private,
      openingBalance: 100,
    );
    final euro = Account.create(
      name: 'Euro',
      type: AccountType.checking,
      currencyCode: 'EUR',
      ownerProfileId: 'you',
      visibility: VisibilityScope.private,
      openingBalance: 10,
    );
    final archived = Account.create(
      name: 'Old',
      type: AccountType.cash,
      currencyCode: 'USD',
      ownerProfileId: 'you',
      visibility: VisibilityScope.private,
      openingBalance: 999,
    ).copyWith(archived: true);
    final worth = MoneyMath.netWorthMain(
      accounts: [checking, euro, archived],
      transactions: [
        MoneyTransaction.create(
          type: TransactionType.expense,
          amount: 25,
          currencyCode: 'USD',
          accountId: checking.id,
          categoryId: 'groceries',
          ownerProfileId: 'you',
          visibility: VisibilityScope.private,
          date: DateTime(2026, 8, 2),
        ),
      ],
      mainCurrency: 'USD',
      rates: usdRates,
    );
    // 100 - 25 + 11.51 = 86.51
    expect(worth, 86.51);
  });

  test('portfolio gain, percent, fee, and allocation match a hand total', () {
    final holding = InvestmentHolding.create(
      ticker: 'VWCE',
      displayName: 'VWCE',
      shares: 0,
      averageCostPerShare: 0,
      currencyCode: 'EUR',
      ownerProfileId: 'you',
      visibility: VisibilityScope.private,
    );
    final other = InvestmentHolding.create(
      ticker: 'CASH',
      displayName: 'Cash',
      shares: 1,
      averageCostPerShare: 50,
      currencyCode: 'USD',
      ownerProfileId: 'you',
      visibility: VisibilityScope.private,
    );
    final buy = ShareTransaction.create(
      holdingId: holding.id,
      type: ShareTransactionType.buy,
      date: DateTime(2026, 1, 2),
      shares: 10,
      pricePerShare: 100,
      fee: 5,
    );
    final totals = PortfolioMath.summarize(
      holdings: [holding, other],
      quotes: {
        'VWCE': CachedQuote(
          symbol: 'VWCE',
          price: 110,
          currency: 'EUR',
          fetchedAt: DateTime.utc(2026, 8, 2),
          source: 'hand',
        ),
        'CASH': CachedQuote(
          symbol: 'CASH',
          price: 50,
          currency: 'USD',
          fetchedAt: DateTime.utc(2026, 8, 2),
          source: 'hand',
        ),
      },
      mainCurrency: 'USD',
      rates: usdRates,
      shareTransactions: [buy],
    );
    final vwce = totals.holdings.firstWhere((v) => v.holding.ticker == 'VWCE');
    // Portfolio conversion keeps full precision (display rounds later).
    // Cost (10*100+5) EUR * 1.151393 = 1157.149965
    const cost = 1005 * 1.151393;
    const market = 1100 * 1.151393;
    expect(vwce.costMain, closeTo(cost, 1e-9));
    expect(vwce.marketMain, closeTo(market, 1e-9));
    expect(vwce.unrealizedPlMain, closeTo(market - cost, 1e-9));
    expect(
      vwce.unrealizedPlPercent,
      closeTo((market - cost) / cost * 100, 1e-9),
    );
    final alloc = vwce.allocationPercent +
        totals.holdings
            .firstWhere((v) => v.holding.ticker == 'CASH')
            .allocationPercent;
    expect(alloc, closeTo(100, 0.0001));
    expect(totals.marketMain, closeTo(market + 50, 1e-6));
  });

  test('zero shares and a zero cost do not divide by zero', () {
    final holding = InvestmentHolding.create(
      ticker: 'ZERO',
      displayName: 'Zero',
      shares: 0,
      averageCostPerShare: 0,
      currencyCode: 'USD',
      ownerProfileId: 'you',
      visibility: VisibilityScope.private,
    );
    final totals = PortfolioMath.summarize(
      holdings: [holding],
      quotes: const {},
      mainCurrency: 'USD',
      rates: usdRates,
      shareTransactions: const [],
    );
    expect(totals.holdings.single.allocationPercent, 0);
    expect(totals.holdings.single.totalPlPercent, isNull);
    expect(totals.marketMain, 0);
  });
}
