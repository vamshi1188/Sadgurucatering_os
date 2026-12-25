import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/app/sadguru_app.dart';
import 'package:sadguru_catering/config/app_config.dart';
import 'package:sadguru_catering/config/environment.dart';
import 'package:sadguru_catering/features/events/screens/create_event_screen.dart';
import 'package:sadguru_catering/features/expenses/screens/create_expense_screen.dart';
import 'package:sadguru_catering/features/income/screens/create_income_screen.dart';
import 'package:sadguru_catering/features/workers/screens/event_workers_screen.dart';

import '../../support/test_api_client.dart';
import '../../support/authentication_fixture.dart';

void main() {
  const config = AppConfig(
    environment: AppEnvironment.development,
    apiBaseUrl: 'http://test.invalid',
  );
  testWidgets(
    'owner shortcuts reach all four workflows and refresh after return',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final paths = <String>[];
      await tester.pumpWidget(
        SadguruApp(
          config: config,
          apiClient: createTestApiClient(
            includeTestEvent: true,
            onRequest: (q) => paths.add(q.path),
          ),
          initialAuthenticationState: authenticatedOwner,
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final button = find.text(label);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      for (final entry in <String, Type>{
        'New Event': CreateEventScreen,
        'Add Income': CreateIncomeScreen,
        'Add Expense': CreateExpenseScreen,
        'Pay Worker': EventWorkersScreen,
      }.entries) {
        paths.clear();
        await tap(entry.key);
        if (entry.key != 'New Event') {
          expect(find.text('Choose an event'), findsOneWidget);
          await tap('Wedding Reception');
        }
        expect(find.byType(entry.value), findsOneWidget);
        if (entry.key == 'Pay Worker') {
          expect(
            paths,
            containsAll(['/events/42/workers', '/events/42/serving']),
          );
        }
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(paths, contains('/dashboard/analytics'));
      }
    },
  );
}
