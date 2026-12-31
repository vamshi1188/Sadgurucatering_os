import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/core/network/api_exception.dart';
import 'package:sadguru_catering/features/dashboard/services/dashboard_date_range_service.dart';
import 'package:sadguru_catering/features/events/controllers/event_controller.dart';
import 'package:sadguru_catering/features/events/models/event.dart';
import 'package:sadguru_catering/features/events/models/event_query.dart';
import 'package:sadguru_catering/features/events/models/event_status.dart';
import 'package:sadguru_catering/features/events/screens/event_list_screen.dart';
import 'package:sadguru_catering/features/events/widgets/event_card.dart';
import 'package:sadguru_catering/features/events/services/event_service_contract.dart';
import 'package:sadguru_catering/localization/app_localizations.dart';

Event fixture(int id, EventStatus status, {String? date}) => Event(
  id: id,
  title: 'Lunch $id',
  eventDate: date ?? dayKey(indiaToday()),
  venue: 'Kompally',
  guestCount: id * 10,
  status: status,
  createdAt: DateTime.utc(2025, 1, id),
  updatedAt: DateTime.utc(2025, 2, id),
);

class _Service implements EventServiceContract {
  _Service(this.events);
  List<Event> events;
  bool conflict = false, failed = false;
  int edits = 0;
  Completer<List<Event>>? delayed;
  @override
  Future<List<Event>> getEvents() async {
    if (failed) {
      throw const ApiException(message: 'Unavailable', statusCode: 503);
    }
    if (delayed != null) return delayed!.future;
    return events;
  }

  @override
  Future<Event> getEvent(int id) async => events.singleWhere((e) => e.id == id);
  @override
  Future<Event> updateEvent(Event updated) async {
    edits++;
    if (failed) {
      throw const ApiException(message: 'Unavailable', statusCode: 503);
    }
    events = [
      for (final item in events)
        if (item.id == updated.id) updated else item,
    ];
    return updated;
  }

  @override
  Future<Event> updateStatus(int id, EventStatus status) async =>
      updateEvent((await getEvent(id)).copyWith(status: status));
  @override
  Future<void> deleteEvent(int id) async {
    if (conflict) {
      throw const ApiException(message: 'Linked history', statusCode: 409);
    }
    events = events.where((e) => e.id != id).toList();
  }

  @override
  Future<Event> createEvent({
    required String title,
    required String eventDate,
    required String venue,
    required int guestCount,
  }) async {
    final result = fixture(
      99,
      EventStatus.upcoming,
      date: eventDate,
    ).copyWith(title: title, venue: venue, guestCount: guestCount);
    events = [...events, result];
    return result;
  }
}

Widget list(
  EventController c, {
  bool owner = true,
  ValueChanged<Event>? onView,
  String language = 'en',
  double scale = 1,
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: Locale(language),
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(scale)),
    child: Scaffold(
      body: EventListScreen(
        controller: c,
        canEdit: owner,
        onCreateEvent: owner ? () {} : null,
        onCalendar: () {},
        onEventTap: onView,
      ),
    ),
  ),
);
Future<void> tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> menu(WidgetTester t) => tap(t, find.byIcon(Icons.more_vert).first);

void main() {
  test('Indian midnight, full calendar presets and inclusive custom dates', () {
    final today = indiaToday(DateTime.utc(2026, 12, 31, 18, 30));
    expect(dayKey(today), '2027-01-01');
    final query = EventQuery()..custom = (from: '2000-02-29', to: '2000-03-01');
    final expected = [
      '',
      '2027-01-01/2027-01-01',
      '2027-01-02/2027-01-02',
      '2026-12-28/2027-01-03',
      '2027-01-01/2027-01-31',
      '2026-12-01/2026-12-31',
      '2027-01-01/2027-12-31',
      '2000-02-29/2000-03-01',
    ];
    for (final dates in EventDates.values) {
      query.dates = dates;
      final range = query.range(today);
      expect(
        range == null ? '' : '${range.from}/${range.to}',
        expected[dates.index],
      );
    }
    expect(
      query.apply([
        for (final d in ['2000-02-28', '2000-02-29', '2000-03-01'])
          fixture(d.hashCode % 100, EventStatus.upcoming, date: d),
      ], today),
      hasLength(2),
    );
  });
  test('operational groups, overdue status, every sort and stable ID ties', () {
    final today = DateTime.utc(2026, 9, 10);
    final events = [
      fixture(
        1,
        EventStatus.upcoming,
        date: '2026-09-11',
      ).copyWith(title: 'zebra'),
      fixture(3, EventStatus.completed, date: '2026-09-08'),
      fixture(4, EventStatus.running, date: '2026-09-12'),
      fixture(2, EventStatus.upcoming, date: '2026-09-09'),
      fixture(5, EventStatus.completed, date: '2026-09-09'),
      fixture(6, EventStatus.upcoming, date: '2026-09-10'),
    ];
    final q = EventQuery();
    expect(q.apply(events, today).map((e) => q.group(e, today)), [
      EventGroup.running,
      EventGroup.overdue,
      EventGroup.today,
      EventGroup.tomorrow,
      EventGroup.completed,
      EventGroup.completed,
    ]);
    expect(events[3].status, EventStatus.upcoming);
    final orders = [
      [4, 2, 6, 1, 5, 3],
      [4, 1, 6, 2, 5, 3],
      [3, 2, 5, 6, 1, 4],
      [6, 5, 4, 3, 2, 1],
      [6, 5, 4, 3, 2, 1],
      [2, 3, 4, 5, 6, 1],
    ];
    for (final sort in EventSort.values) {
      q.sort = sort;
      expect(q.apply(events, today).map((e) => e.id), orders[sort.index]);
    }
  });
  test('only one create or edit runs at a time and each success notifies dependants once', () async {
    int changes = 0;
    final service = _Service([]);
    final c = EventController(service, onChanged: () => changes++);
    Future<bool> create() => c.createEvent(
      title: 'Lunch',
      eventDate: '2025-04-01',
      venue: 'Hall',
      guestCount: 5,
    );
    final first = create();
    final second = create();
    expect(await second, isFalse);
    expect(await first, isTrue);
    expect(service.events, hasLength(1));
    final edit = c.updateEvent(c.events.single.copyWith(guestCount: 0));
    final repeated = c.updateEvent(c.events.single.copyWith(guestCount: 20));
    expect(await repeated, isFalse);
    expect(await edit, isTrue);
    expect(c.events.single.guestCount, 0);
    expect(changes, 2);
    expect(service.edits, 1);
    c.dispose();
  });

  test('an earlier list response cannot replace an edit', () async {
    final original = fixture(42, EventStatus.completed);
    final service = _Service([original]);
    final c = EventController(service);
    await c.load();
    await c.selectEvent(42);
    service.delayed = Completer();
    final loading = c.refresh();
    await c.updateEvent(original.copyWith(title: 'Changed'));
    service.delayed!.complete([original]);
    await loading;
    expect(c.events.single.title, 'Changed');
    expect(c.selectedEvent?.title, 'Changed');
    c.dispose();
  });

  testWidgets(
    'combines status, immediate search, date and reset, with a stale refresh',
    (t) async {
      final service = _Service([
        fixture(42, EventStatus.running),
        fixture(51, EventStatus.completed, date: '2000-02-29'),
      ]);
      final c = EventController(service);
      await t.pumpWidget(list(c));
      await t.pumpAndSettle();
      await tap(t, find.text('Running').first);
      expect(find.text('1 of 2'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'kOMpALLy');
      await t.pump();
      expect(find.text('Lunch 42'), findsOneWidget);
      await tap(t, find.byTooltip('Event Date'));
      await tap(t, find.text('Today').last);
      await t.enterText(find.byType(TextField), '#51');
      await t.pumpAndSettle();
      expect(find.text('No events match these filters.'), findsOneWidget);
      await tap(t, find.byTooltip('Clear search'));
      await tap(t, find.widgetWithText(ChoiceChip, 'Completed'));
      expect(find.text('0 of 2'), findsOneWidget);
      await tap(t, find.text('Reset filters'));
      await t.enterText(find.byType(TextField), 'LUNCH 51');
      await t.pump();
      expect(find.text('Lunch 51'), findsOneWidget);
      service.failed = true;
      await c.refresh();
      await t.pumpAndSettle();
      expect(find.textContaining('Couldn’t refresh'), findsOneWidget);
      expect(find.text('Lunch 51'), findsOneWidget);
    },
  );
  testWidgets(
    'card menu follows the full lifecycle without opening the workspace',
    (t) async {
      final c = EventController(_Service([fixture(42, EventStatus.completed)]));
      int opens = 0;
      await t.pumpWidget(list(c, onView: (_) => opens++));
      await t.pumpAndSettle();
      for (final (label, result) in [
        ('Reopen Event', EventStatus.running),
        ('Move Back to Upcoming', EventStatus.upcoming),
        ('Start Event', EventStatus.running),
        ('Complete Event', EventStatus.completed),
      ]) {
        final before = c.events.single.status;
        await menu(t);
        expect(find.text('Edit Event'), findsOneWidget);
        expect(find.text('Delete Event'), findsOneWidget);
        expect(
          find.text('Start Event'),
          before == EventStatus.upcoming ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Complete Event'),
          before == EventStatus.running ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Reopen Event'),
          before == EventStatus.completed ? findsOneWidget : findsNothing,
        );
        await tap(t, find.text(label));
        expect(c.events.single.status, before);
        expect(find.textContaining('will move to'), findsOneWidget);
        await tap(t, find.text(label));
        expect(c.events.single.status, result);
        final name = result.name[0].toUpperCase() + result.name.substring(1);
        final summary = find
            .ancestor(of: find.text(name).first, matching: find.byType(Column))
            .first;
        expect(
          find.descendant(of: summary, matching: find.text('1')),
          findsOneWidget,
        );
      }
      expect(opens, 0);
      await menu(t);
      await tap(t, find.text('View Event'));
      expect(opens, 1);
    },
  );
  testWidgets(
    'card edits prefill, validate, retain failed changes and preserve filters',
    (t) async {
      final service = _Service([
        fixture(42, EventStatus.completed, date: '2000-02-29'),
      ]);
      final c = EventController(service);
      await t.pumpWidget(list(c));
      await t.pumpAndSettle();
      await tap(t, find.widgetWithText(ChoiceChip, 'Completed'));
      await menu(t);
      await tap(t, find.text('Edit Event'));
      expect(find.text('29/02/2000'), findsOneWidget);
      expect(find.text('Lunch 42'), findsOneWidget);
      expect(find.text('Kompally'), findsOneWidget);
      expect(find.text('420'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, 'Corrected');
      await t.enterText(find.byType(TextFormField).last, '2147483648');
      await tap(t, find.text('Save Changes'));
      expect(find.text('Enter a valid guest count.'), findsOneWidget);
      expect(service.edits, 0);
      await t.enterText(find.byType(TextFormField).last, '0');
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(t, find.text('Keep editing'));
      service.failed = true;
      await tap(t, find.text('Save Changes'));
      expect(find.text('Corrected'), findsOneWidget);
      expect(find.textContaining('temporarily unavailable'), findsOneWidget);
      service.failed = false;
      await tap(t, find.text('Save Changes'));
      expect(c.events.single.guestCount, 0);
      expect(c.events.single.status, EventStatus.completed);
      expect(find.text('Corrected'), findsOneWidget);
      expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Completed'))
            .selected,
        isTrue,
      );
    },
  );
  testWidgets(
    'deletion conflict preserves card, successful retry updates count',
    (t) async {
      final service = _Service([fixture(42, EventStatus.completed)])
        ..conflict = true;
      await t.pumpWidget(list(EventController(service)));
      await t.pumpAndSettle();
      for (final conflict in [true, false]) {
        service.conflict = conflict;
        await menu(t);
        await tap(t, find.text('Delete Event'));
        await tap(t, find.text('Delete Event'));
        if (conflict) {
          expect(
            find.textContaining('financial records or worker history'),
            findsOneWidget,
          );
          expect(find.text('Lunch 42'), findsOneWidget);
        }
      }
      expect(
        t.widget<Text>(find.byKey(const ValueKey('event-count'))).data,
        '0',
      );
      expect(find.text('No events available'), findsOneWidget);
    },
  );
  testWidgets('supervisor menu only offers viewing', (t) async {
    await t.pumpWidget(
      list(
        EventController(_Service([fixture(42, EventStatus.running)])),
        owner: false,
      ),
    );
    await t.pumpAndSettle();
    await menu(t);
    expect(find.text('View Event'), findsOneWidget);
    for (final label in [
      'Complete Event',
      'Edit Event',
      'Delete Event',
      'Create Event',
    ]) {
      expect(find.text(label), findsNothing);
    }
  });
  for (final language in ['en', 'te']) {
    testWidgets('narrow scaled phone renders and scrolls in $language', (
      t,
    ) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        list(
          EventController(_Service([fixture(42, EventStatus.running)])),
          language: language,
          scale: 1.8,
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byType(EventCard),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
