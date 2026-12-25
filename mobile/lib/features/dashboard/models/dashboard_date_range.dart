import 'dashboard_period.dart';

typedef DashboardDateRange = ({String from, String to});
typedef ReportFilter = ({FinancialPeriod period, DashboardDateRange? custom});

const monthToDate = (period: FinancialPeriod.thisMonth, custom: null);

extension DateQuery on ReportFilter {
  Map<String, dynamic> get query => {
    'period': period.code,
    if (custom case final range?) ...{'from': range.from, 'to': range.to},
  };
}
