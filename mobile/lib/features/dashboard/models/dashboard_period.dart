enum FinancialPeriod {
  today('today'),
  yesterday('yesterday'),
  thisWeek('this_week'),
  lastWeek('last_week'),
  thisMonth('this_month'),
  lastMonth('last_month'),
  thisYear('this_year'),
  lastYear('last_year'),
  financialYear('financial_year'),
  allTime('all'),
  custom('custom');

  const FinancialPeriod(this.code);
  final String code;
}

enum EventPeriod {
  today,
  tomorrow,
  next7,
  next15,
  next30,
  thisMonth,
  nextMonth,
  custom,
}

enum Basis { event, transaction }

enum Comparison { wow, mom, yoy }

enum DashboardAction { newEvent, income, expense, payment }
