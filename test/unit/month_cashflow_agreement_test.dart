import 'package:flutter_test/flutter_test.dart';
import 'package:zentho/data/services/fx_rate_service.dart';
import 'package:zentho/domain/models/models.dart';
import 'package:zentho/domain/services/budget_forecast.dart';
import 'package:zentho/domain/services/money_math.dart';
import 'package:zentho/domain/services/month_cashflow.dart';
import 'package:zentho/domain/services/recurrence_period.dart';

/// Adrian's December screens: Home +107.01, Budgets plan −175.79.
/// The 282.80 gap is leftover budget room counted only in the plan.
void main() {
  const owner = 'adrian';
  final asOf = DateTime(2026, 12, 9);
  final account = Account(
    id: 'chk',
    name: 'Checking',
    type: AccountType.checking,
    currencyCode: 'CHF',
    ownerProfileId: owner,
    visibility: VisibilityScope.shared,
    openingBalance: 48000,
  );
  final salary = SpendCategory(
    id: 'salary',
    name: 'Salary',
    iconName: 'pay',
    colorHex: 1,
    isIncome: true,
  );
  final rent = SpendCategory(
    id: 'rent',
    name: 'Rent',
    iconName: 'home',
    colorHex: 1,
    isIncome: false,
  );
  final fun = SpendCategory(
    id: 'fun',
    name: 'Fun',
    iconName: 'fun',
    colorHex: 1,
    isIncome: false,
  );
  final transactions = [
    MoneyTransaction(
      id: 'in',
      type: TransactionType.income,
      amount: 9950,
      currencyCode: 'CHF',
      accountId: account.id,
      categoryId: salary.id,
      ownerProfileId: owner,
      visibility: VisibilityScope.shared,
      date: DateTime(2026, 12, 1),
      isRecurring: true,
      recurrencePeriod: RecurrencePeriod.monthly,
    ),
    MoneyTransaction(
      id: 'out',
      type: TransactionType.expense,
      amount: 9842.99,
      currencyCode: 'CHF',
      accountId: account.id,
      categoryId: rent.id,
      ownerProfileId: owner,
      visibility: VisibilityScope.shared,
      date: DateTime(2026, 12, 2),
      isRecurring: true,
      recurrencePeriod: RecurrencePeriod.monthly,
    ),
  ];
  final budgets = [
    BudgetCategory(
      id: 'fun-budget',
      categoryId: fun.id,
      monthKey: '2026-12',
      allocated: 282.80,
      visibility: VisibilityScope.shared,
      ownerProfileId: owner,
    ),
  ];
  final rates = FxRateService.defaultRatesFor('CHF');

  BudgetForecastSummary project({List<BudgetCategory>? withBudgets}) {
    return BudgetForecast.project(
      accounts: [account],
      transactions: transactions,
      budgets: withBudgets ?? budgets,
      mainCurrency: 'CHF',
      rates: rates,
      horizon: ForecastHorizon.y1,
      now: asOf,
    );
  }

  test('Home and Budgets monthly net match; the plan can have the other sign', () {
    final summary = project();
    final cash = MonthCashflow.compute(
      transactions: transactions,
      monthKeyValue: '2026-12',
      mainCurrency: 'CHF',
      rates: rates,
    );
    final available = MoneyMath.availableToSpend(
      transactions: transactions,
      budgets: budgets,
      monthKeyValue: '2026-12',
      mainCurrency: 'CHF',
      rates: rates,
    );

    expect(cash.income, closeTo(9950, 0.01));
    expect(cash.expenses, closeTo(9842.99, 0.01));
    expect(cash.net, closeTo(107.01, 0.01));
    expect(available, closeTo(cash.net, 0.001));
    expect(summary.monthIncome, closeTo(cash.income, 0.001));
    expect(summary.monthExpenses, closeTo(cash.expenses, 0.001));
    expect(summary.monthNet, closeTo(107.01, 0.01));

    // Old Budgets figure. Leftover room 282.80 flips the sign.
    expect(summary.monthlyNet, closeTo(-175.79, 0.01));
    expect(summary.leftoverBudgetRoomMonthly, closeTo(282.80, 0.01));
    expect(summary.typicalUnbudgetedOneOffsMonthly, closeTo(0, 0.01));
    expect(
      summary.monthNet - summary.monthlyNet,
      closeTo(
        summary.leftoverBudgetRoomMonthly +
            summary.typicalUnbudgetedOneOffsMonthly,
        0.01,
      ),
    );
    expect(summary.monthNet.sign, 1);
    expect(summary.monthlyNet.sign, -1);
  });

  test('December end of month equals end of year; sign of the plan sets the year ahead', () {
    final negative = project();
    final current = MoneyMath.netWorthMain(
      accounts: [account],
      transactions: transactions,
      mainCurrency: 'CHF',
      rates: rates,
      asOf: asOf,
    );
    expect(negative.endOfYearBalance, closeTo(negative.endOfMonthBalance, 0.01));
    expect(negative.monthlyNet, lessThan(0));
    expect(negative.endOfPeriodBalance, lessThan(current));
    expect(
      negative.endOfPeriodBalance,
      closeTo(current + negative.monthlyNet * 12, 0.01),
    );

    final positive = project(withBudgets: const []);
    expect(positive.endOfYearBalance, closeTo(positive.endOfMonthBalance, 0.01));
    expect(positive.monthlyNet, closeTo(107.01, 0.01));
    expect(positive.monthNet, closeTo(positive.monthlyNet, 0.01));
    expect(positive.endOfPeriodBalance, greaterThan(current));
    expect(
      positive.endOfPeriodBalance,
      closeTo(current + positive.monthlyNet * 12, 0.01),
    );
  });
}
