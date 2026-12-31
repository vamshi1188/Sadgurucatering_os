# Events V2 implementation report

This change is on `feature/mobile-dashboard-v2`. It spans the Android app, Go API, PostgreSQL and React client. It requires schema version 13 before enabling the new clients. No production migration or distribution was performed.

## User workflow

- Open Events to search the loaded list by title, venue or ID. The three counts cover the full list. The results line reflects combined filters. Presets use Indian calendar dates, Monday through Sunday and full calendar months and years. Custom bounds include both endpoints.
- Recommended order shows Running first, then Upcoming by ascending date, then Completed by descending date. Overdue items retain their status. IDs break ties. Choosing another sort removes the operational headings so the requested order holds across the whole list.
- A card opens the workspace. Its menu exposes the allowed actions for that status and role. Owners can create, edit, change status and delete. Supervisors can view. Creation opens the new workspace. The shared form accepts historical dates and zero guests, keeps failed edits and confirms discards.
- Overview shows guests, regular and serving headcounts, recorded income, wage-inclusive expenses, profit, payments and confirmed wages due. The existing Income, Expenses, Profitability and Workers modules remain accessible. Unavailable totals have an explicit state. Failed refreshes retain previous data with a warning.
- The web client now uses username and password, handles required password changes and sends the Go bearer token from browser session storage. The server enforces ownership. The page includes past dates even with future bookings and refreshes the event list, dashboard summaries and affected financials after writes.

## API and data safety

See [section 4 of the API reference](../../backend/API_DOCUMENTATION.txt) for request and response examples. All endpoints use `/api/v1`.

| Request | Behavior |
| --- | --- |
| `PATCH /events/{id}` | Partial details update in all statuses. Both clients supply the original quoted `updated_at` in `If-Match`. A stale edit returns 409. Older callers may omit the header, in which case the last write to a shared field wins. |
| `PATCH /events/{id}/status` | Upcoming ↔ Running ↔ Completed. The conditional write checks the status and timestamp read by the service. Skipped, same-state and stale transitions return 409. |
| `DELETE /events/{id}` | Returns 204 for an unreferenced event or 409 for linked history. No force option. |

Migration `000013_protect_event_finance` changes the two finance foreign keys from CASCADE to RESTRICT. Existing assignment, serving group and claim constraints protect payroll, payments and historical assignments. Their checks apply to concurrent writes as well. The down migration refuses to restore cascades on a database with events.

Edits retain the original ID, creation time and status. Lifecycle updates only touch status and update time. No completion hook generates payroll. Event-date reports move with the booking, including earnings and workforce counts. Transaction and payment dates stay fixed. The overview uses the server’s profit, with wage estimates identified separately. Paid and outstanding amounts are informational and never deducted again.

The mobile list updates from mutation responses. Active calendar, dashboard and worker screens reload when the workspace closes. Inactive tabs fetch their selected periods when reopened. English and Telugu localization files are generated from the ARB sources.

## Verification

| Check | Result |
| --- | --- |
| Go tests and race detection | 175 top-level tests passed across 18 packages with tests, using isolated PostgreSQL 16 databases. Both command packages built. `go vet ./...` and `go build ./...` passed. |
| Database | Verified the two original cascades at version 12 and all five validated restrictive event references at version 13. Tested historical upgrades and rollback guards, conflicting edits, competing transitions, repeated reopening, protected deletion, payment preservation and period changes. |
| Flutter | Dependency resolution, localization generation, formatting and analysis passed. 395 tests passed, including live loopback health and event mutation tests, small-screen English and Telugu widgets, Dashboard and Workers. |
| React | `npm ci`, lint, all 29 tests and production build passed. A local Chrome run against Go covered owner login, creation, historical editing with zero guests, all four transitions, financials, deletion and logout. |
| Android | Built and signature-verified the separate debug package `com.sadgurucatering.sadguru_catering.dashboardqa` with the development URL `http://127.0.0.1:38932/api/v1`. The APK is at `mobile/build/app/outputs/flutter-apk/app-debug.apk`. |
| Physical device | The Flutter integration journey passed on a Samsung SM-S931B running Android 17 with an isolated Go API and PostgreSQL 16. It covered owner and supervisor access, English and Telugu, payroll, settlements, calendar, search, editing a completed event to zero guests, repeated reopening, returning to Upcoming, preserved ₹42,800 profit, blocked deletion with history and successful deletion without history. |
| Limits | Production signing remains unverified because the checkout had no private release signing configuration. |

## Rollout

Use the [backup and restoration instructions](../deployment/workforce.md#back-up-and-rehearse-restoration), then the [exact Compose commands and schema checks](../deployment/workforce.md#apply-the-approved-release) with the approved revision and existing private configuration. Pause writes during backup and migration. Verify the clean cursor, five foreign keys, API and proxy health and owner and supervisor reads before resuming. Retain schema 13 on application rollback. The [Android checks](../deployment/workforce.md#android-acceptance) cover the separate QA package, test device, signing and HTTPS prerequisites.

To reproduce the local verification APK from the repository root, run the following with a matching isolated API and an ADB reverse tunnel for device use.

~~~bash
cd mobile
flutter pub get
flutter gen-l10n
flutter build apk --debug --dart-define=APP_ENV=development \
  --dart-define=API_BASE_URL=http://127.0.0.1:38932/api/v1
~~~

Suggested commit message

`feat(events): redesign Android workflows and protect event history across clients`

## Files created and modified

A plus sign marks a new file. The remaining files were updated.

| Directory | Files |
| --- | --- |
| `backend` | `API_DOCUMENTATION.txt` |
| `backend/internal/app` | `+events_v2_test.go` |
| `backend/internal/events` | `+handler_test.go`, `handler.go`, `repository.go`, `service.go`, `service_test.go` |
| `backend/internal/middleware` | `cors.go`, `middleware_test.go` |
| `backend/internal/migrations` | `workforce_upgrade_test.go` |
| `backend/internal/router` | `router.go`, `router_test.go` |
| `backend/migrations` | `+000013_protect_event_finance.down.sql`, `+000013_protect_event_finance.up.sql` |
| `docs` | `README.md` |
| `docs/deployment` | `workforce.md` |
| `docs/development` | `+events-v2.md` |
| `frontend/src/api` | `auth.ts`, `client.ts`, `events.ts` |
| `frontend/src/auth` | `AuthContext.tsx`, `auth-context.ts` |
| `frontend/src/pages` | `+EventMutations.test.tsx`, `EventsPage.tsx`, `LoginPage.tsx` |
| `frontend/src/routes` | `pages.tsx` |
| `frontend/src/styles` | `globals.css` |
| `mobile/integration_test` | `dashboard_journey_test.dart` |
| `mobile/integration_test` | `dashboard_journey_test.dart` |
| `mobile/lib/core/network` | `api_client.dart` |
| `mobile/lib/features/application_shell/screens` | `application_shell_screen.dart` |
| `mobile/lib/features/events/controllers` | `event_controller.dart` |
| `mobile/lib/features/events/models` | `+event_query.dart` |
| `mobile/lib/features/events/screens` | `create_event_screen.dart`, `event_details_screen.dart`, `event_list_screen.dart` |
| `mobile/lib/features/events/services` | `event_service.dart`, `event_service_contract.dart` |
| `mobile/lib/features/events/widgets` | `+event_actions.dart`, `+event_overview.dart`, `event_card.dart`, `event_list.dart` |
| `mobile/lib/localization` | `app_en.arb`, `app_localizations.dart`, `app_localizations_en.dart`, `app_localizations_te.dart`, `app_te.arb` |
| `mobile/test/features/application_shell` | `application_shell_screen_test.dart` |
| `mobile/test/features/events` | `+events_v2_test.dart`, `create_event_screen_test.dart`, `event_controller_test.dart`, `event_details_screen_test.dart`, `event_list_screen_test.dart`, `event_service_test.dart` |
| `mobile/test/integration` | `+live_events_test.dart` |
| `mobile/test/support` | `test_api_client.dart` |
