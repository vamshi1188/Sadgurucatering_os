import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sadguru_catering/app/sadguru_app.dart';
import 'package:sadguru_catering/config/app_config.dart';
import 'package:sadguru_catering/config/environment.dart';
import 'package:sadguru_catering/features/authentication/models/authentication_state.dart';

import '../../support/test_api_client.dart';
import '../../support/authentication_fixture.dart';

void main() {
  late AppConfig config;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    config = const AppConfig(
      environment: AppEnvironment.development,
      apiBaseUrl: 'http://127.0.0.1:1/api/v1',
    );
  });

  testWidgets(
    'five destinations and owner registration fit a narrow phone in both languages',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        SadguruApp(
          config: config,
          apiClient: createTestApiClient(),
          initialAuthenticationState: authenticatedOwner,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<NavigationDestination>(
              find.byType(NavigationDestination),
            )
            .map((d) => d.label),
        ['Dashboard', 'Events', 'Workers', 'Finance', 'Settings'],
      );
      await tester.tap(find.text('Workers'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add worker'));
      await tester.pumpAndSettle();
      expect(find.text('Worker name'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.language));
      await tester.pumpAndSettle();
      await tester.tap(find.text('తెలుగు'));
      await tester.pumpAndSettle();
      expect(find.text('సిబ్బంది'), findsWidgets);
      await tester.tap(find.byTooltip('సిబ్బందిని చేర్చండి'));
      await tester.pumpAndSettle();
      expect(find.text('పేరు'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'owner opens existing assignment payment form from outstanding wages',
    (tester) async {
      final requests = <String>[];
      await tester.pumpWidget(
        SadguruApp(
          config: config,
          apiClient: createTestApiClient(
            onRequest: (options) => requests.add(options.path),
          ),
          initialAuthenticationState: authenticatedOwner,
        ),
      );
      await tester.pumpAndSettle();
      Future<void> open(String text) async {
        final label = find.text(text).first;
        if (label.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            label,
            200,
            scrollable: find.byType(Scrollable).first,
          );
        }
        await tester.ensureVisible(label);
        await tester.pumpAndSettle();
        await tester.tap(label);
        await tester.pumpAndSettle();
      }

      await open('Workers');
      await open('This Month');
      await open('Reports');
      await open('Outstanding wages');
      await open('View unpaid assignments');
      await open('Record payment');
      expect(
        requests,
        containsAll([
          '/workers/outstanding',
          '/workers/1/events',
          '/events/12/workers',
        ]),
      );
      expect(find.text('Record worker payment'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        requests.where((path) => path == '/workers/1/events'),
        hasLength(2),
      );
      expect(requests, isNot(contains('/event-workers/10/payments')));
    },
  );

  testWidgets('starts on dashboard', (tester) async {
    final apiClient = createTestApiClient();

    await tester.pumpWidget(
      SadguruApp(
        config: config,
        apiClient: apiClient,
        initialAuthenticationState: authenticatedOwner,
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Events'), findsOneWidget);
    expect(find.text('Workers'), findsOneWidget);
    expect(find.text('Finance'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('switches between application tabs', (tester) async {
    var financeRequests = 0;
    final apiClient = createTestApiClient(
      onRequest: (options) {
        if (options.path.endsWith('/finance/summary')) {
          financeRequests++;
        }
      },
    );

    await tester.pumpWidget(
      SadguruApp(
        config: config,
        apiClient: apiClient,
        initialAuthenticationState: authenticatedOwner,
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();

    expect(find.text('Events'), findsWidgets);
    expect(find.text('Finance'), findsOneWidget);

    await tester.tap(find.text('Workers'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );
    expect(find.text('₹4,500.00'), findsWidgets);
    expect(find.byTooltip('Add worker'), findsOneWidget);
    await tester.tap(find.text('Finance'));
    await tester.pumpAndSettle();

    expect(find.text('Finance'), findsWidgets);
    expect(find.text('Events'), findsOneWidget);
    expect(find.text('Event-wise Breakdown'), findsOneWidget);
    expect(financeRequests, 1);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Finance'), findsOneWidget);
    expect(find.text('Application'), findsOneWidget);
    expect(find.text('Share App'), findsOneWidget);
    expect(find.text('User Management'), findsOneWidget);

    await tester.tap(find.text('Finance'));
    await tester.pumpAndSettle();
    expect(financeRequests, 2);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('User Management'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('User Management'));
    await tester.pumpAndSettle();
    expect(find.text('User Management'), findsOneWidget);
    expect(find.text('Create user'), findsOneWidget);
    expect(find.text('No users available'), findsOneWidget);
  });

  testWidgets(
    'Events opens the calendar and opens the new workspace after a single creation',
    (tester) async {
      final calls = <String>[];
      await tester.pumpWidget(
        SadguruApp(
          config: config,
          apiClient: createTestApiClient(
            onRequest: (r) => calls.add('${r.method} ${r.path}'),
          ),
          initialAuthenticationState: authenticatedOwner,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Events'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open calendar'));
      await tester.pumpAndSettle();
      expect(find.text('Event calendar'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Event'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'Wedding Reception');
      await tester.tap(fields.at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(2), 'Sadguru Function Hall');
      await tester.enterText(fields.at(3), '500');
      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();
      expect(find.text('Event Workspace'), findsOneWidget);
      expect(calls.where((v) => v == 'POST /events'), hasLength(1));
      expect(calls, contains('GET /events/42'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Wedding Reception'), findsOneWidget);
    },
  );

  testWidgets('opens event details when an event is tapped', (tester) async {
    final apiClient = createTestApiClient(includeTestEvent: true);

    await tester.pumpWidget(
      SadguruApp(
        config: config,
        apiClient: apiClient,
        initialAuthenticationState: authenticatedOwner,
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();

    expect(find.text('Wedding Reception'), findsOneWidget);

    await tester.tap(find.text('Wedding Reception'));
    await tester.pumpAndSettle();

    expect(find.text('Event Workspace'), findsOneWidget);
    expect(find.text('Wedding Reception'), findsOneWidget);
    expect(find.text('Sadguru Function Hall'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    expect(find.text('Event Information'), findsOneWidget);

    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();

    expect(find.text('Total Income'), findsOneWidget);
    expect(find.text('Add Income'), findsOneWidget);

    await tester.tap(find.text('Expenses'));
    await tester.pumpAndSettle();

    expect(find.text('Total Expenses'), findsOneWidget);
    expect(find.text('Add Expense'), findsOneWidget);
  });

  testWidgets('supervisors can view data without mutation controls', (
    tester,
  ) async {
    final apiClient = createTestApiClient(includeTestEvent: true);

    await tester.pumpWidget(
      SadguruApp(
        config: config,
        apiClient: apiClient,
        initialAuthenticationState: const AuthenticationState.authenticated(
          user: AuthenticatedUser(
            id: 2,
            username: 'supervisor',
            role: 'supervisor',
            mustChangePassword: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Workers'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add worker'), findsNothing);
    expect(find.text('₹4,500.00'), findsWidgets);
    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();
    expect(find.text('Wedding Reception'), findsOneWidget);
    expect(find.text('Create Event'), findsNothing);

    await tester.tap(find.text('Wedding Reception'));
    await tester.pumpAndSettle();
    expect(find.text('Start Event'), findsNothing);
    expect(find.text('Delete Event'), findsNothing);

    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    expect(find.text('Add Income'), findsNothing);
    expect(find.byIcon(Icons.delete_outline), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('User Management'), findsNothing);
  });
}
