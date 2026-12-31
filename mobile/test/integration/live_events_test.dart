import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/core/network/api_client.dart';
import 'package:sadguru_catering/core/network/api_exception.dart';
import 'package:sadguru_catering/features/authentication/services/authentication_service.dart';
import 'package:sadguru_catering/features/events/models/event_status.dart';
import 'package:sadguru_catering/features/events/services/event_service.dart';

import '../support/fake_token_storage.dart';

void main() {
  const url = String.fromEnvironment('API_BASE_URL');
  const password = String.fromEnvironment('QA_OWNER');
  test(
    'isolated Go API accepts Flutter edits and lifecycle changes',
    () async {
      final uri = Uri.parse(url);
      if (uri.scheme != 'http' ||
          uri.host != '127.0.0.1' ||
          uri.path != '/api/v1' ||
          const String.fromEnvironment('APP_ENV') != 'development') {
        fail('Requires a loopback development API.');
      }
      final storage = FakeTokenStorage();
      final client = ApiClient(baseUrl: url, secureStorage: storage);
      final auth = AuthenticationService(client, storage);
      await auth.login('admin', password);
      addTearDown(auth.logout);
      final service = EventService(client);
      final event = await service.createEvent(
        title: 'Temporary QA',
        eventDate: '2025-02-01',
        venue: 'Fixture',
        guestCount: 10,
      );
      final edited = await service.updateEvent(
        event.copyWith(guestCount: 0, title: 'Edited', eventDate: '2024-02-29'),
      );
      expect(edited.guestCount, 0);
      expect(edited.eventDate, '2024-02-29');
      await expectLater(
        service.updateEvent(event),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 409)),
      );
      for (final status in [
        EventStatus.running,
        EventStatus.completed,
        EventStatus.running,
        EventStatus.upcoming,
      ]) {
        final updated = await service.updateStatus(event.id, status);
        expect(updated.status, status);
        expect(updated.title, 'Edited');
      }
      await service.deleteEvent(event.id);
      expect(
        (await service.getEvents()).where((e) => e.id == event.id),
        isEmpty,
      );
    },
    skip: password.isEmpty || url.isEmpty
        ? 'Supply an isolated API_BASE_URL and one-use QA_OWNER.'
        : false,
  );
}
