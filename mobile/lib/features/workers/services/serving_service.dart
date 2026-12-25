import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../models/serving.dart';
import '../models/workforce_report.dart';

class ServingService {
  const ServingService(this.client, this.guard);
  final ApiClient client;
  final bool Function()? guard;

  Future<ServingGroup?> group(int event) async {
    final response = await client.get<ServingGroup?>(
      '/events/$event/serving',
      parser: (data) {
        if (data is! Json || !data.containsKey('group')) {
          throw const FormatException('Invalid response');
        }
        if (data['group'] == null) return null;
        final group = ServingGroup.fromJson(data['group']);
        if (group.eventId != event) {
          throw const FormatException('Incorrect event');
        }
        return group;
      },
    );
    return response.data;
  }

  Future<void> save(
    int event,
    ServingGroup? group,
    int count,
    String rate,
  ) async {
    final body = {
      'headcount': count,
      'wage_per_person': rate,
      if (group != null) 'version': group.version,
    };
    if (group == null) {
      await client.post<dynamic>(
        '/events/$event/serving',
        data: body,
        sessionGuard: guard,
      );
    } else {
      if (guard != null && !guard!()) {
        throw const ApiException(message: 'Session expired');
      }
      await client.put<dynamic>('/serving/${group.id}', data: body);
    }
  }

  Future<void> confirm(ServingGroup group) async {
    await client.post<dynamic>(
      '/serving/${group.id}/confirm',
      data: {'version': group.version},
      sessionGuard: guard,
    );
  }

  Future<Json> report({
    required String endpoint,
    WorkRange? range,
    required int page,
    String? sort,
  }) async {
    return (await client.get<Json>(
      endpoint,
      queryParameters: {
        if (range != null) 'period': range.period.key,
        if (range?.period == WorkPeriod.custom) ...{
          'from': range!.from,
          'to': range.to,
        },
        'page': page,
        'sort': ?sort,
      },
      parser: (data) {
        if (data is! Json) throw const FormatException('Invalid report');
        if (data['pagination']['page'] != page ||
            data['pagination']['total_pages'] is! int) {
          throw const FormatException('Invalid page');
        }
        final events = endpoint == '/serving/report';
        if (events) {
          validateServingReport(data);
        }
        for (final row in data['items']) {
          if (events) {
            ServingGroup.fromJson(row);
            if (row['event_title'] is! String ||
                DateTime.tryParse(row['event_date']) == null) {
              throw const FormatException('Invalid serving event');
            }
          } else {
            final payment = WorkPayment.fromJson(row);
            if (!payment.payment.serving) {
              throw const FormatException('Invalid group payment');
            }
          }
        }
        return data;
      },
    )).data;
  }
}
