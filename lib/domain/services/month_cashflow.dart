import '../models/models.dart';
import 'money_math.dart';

/// This calendar month's cash, shared by Home and Budgets.
///
/// income = booked income this month
///        + recurring income whose latest booking is in another month
///          (its monthly equivalent)
/// expenses = the same for expenses
/// net = income − expenses
///
/// Leftover category budget room and typical unbudgeted one-offs are not
/// part of this figure. Those belong to the budget plan in [BudgetForecast].
class MonthCashflow {
  const MonthCashflow({required this.income, required this.expenses});

  final double income;
  final double expenses;

  double get net => income - expenses;

  static MonthCashflow compute({
    required List<MoneyTransaction> transactions,
    required String monthKeyValue,
    required String mainCurrency,
    required List<CurrencyRate> rates,
  }) {
    return MonthCashflow(
      income: MoneyMath.incomeInMonthMain(
        transactions: transactions,
        monthKeyValue: monthKeyValue,
        mainCurrency: mainCurrency,
        rates: rates,
        includeExpectedRecurring: true,
      ),
      expenses: MoneyMath.expenseInMonthMain(
        transactions: transactions,
        monthKeyValue: monthKeyValue,
        mainCurrency: mainCurrency,
        rates: rates,
        includeExpectedRecurring: true,
      ),
    );
  }
}
