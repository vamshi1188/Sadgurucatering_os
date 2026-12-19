# Workers verification and EC2 rollout

The implementation started on mvp-0.4 at 4a1b41a. It depends on the event worker feature and clean migration 000008. No new dependency or schema change is required. Read the [operator guide and API contract](../modules/workforce.md) first. The following commands are for an authorized release operator. Run from the repository root unless indicated.

## Check the change locally

~~~bash
git status --short --branch
git diff --check
git diff --stat
(
  cd backend
  gofmt -l .
  go test ./...
  go vet ./...
  go test -race ./...
  go build ./...
)
(
  cd mobile
  flutter pub get
  flutter gen-l10n
  flutter analyze
  flutter test
)
docker compose config --quiet
docker compose build backend
~~~

The three integration tests skip unless their database variables are supplied. To run the whole suite against a new disposable cluster, use Bash on a development machine with Go, OpenSSL and PostgreSQL binaries on PATH. A non-root account and free loopback port 54577 are required. Do not use an application database. The API test requires an empty database on 127.0.0.1. The worker tests use separate schemas in their own empty database. Temporary files remain in the printed private directory after shutdown.

~~~bash
(
  set -eu
  cd backend
  umask 077
  export PATH="$(pg_config --bindir):$PATH"
  d=$(mktemp -d /tmp/workforce-pg.XXXXXXXX)
  printf 'Temporary cluster in %s\n' "$d"
  export PGPASSWORD=$(openssl rand -hex 32)
  initdb -D "$d/data" --auth-local=trust --auth-host=scram-sha-256 \
    --pwfile=<(printf '%s\n' "$PGPASSWORD") --no-locale --encoding=UTF8
  pg_ctl -D "$d/data" -o "-k $d -c listen_addresses=127.0.0.1 -p 54577" -l "$d/run.log" start
  trap 'pg_ctl -D "$d/data" stop' EXIT
  createdb -h "$d" -p 54577 sadguru_workers_test
  createdb -h "$d" -p 54577 sadguru_workers_api_test
  export WORKERS_TEST_DATABASE_URL="postgres:///sadguru_workers_test?host=$d&port=54577&sslmode=disable"
  export WORKERS_API_TEST_DATABASE_URL="postgres://127.0.0.1:54577/sadguru_workers_api_test?sslmode=disable"
  go test -race -count=1 ./...
)
~~~

Verify TestWorkforcePostgresIntegration, TestWorkersPostgresIntegration and TestWorkersAPIEndToEnd. The first uses a fixed December 2026 business clock and checks the November/December totals, zero and unconfirmed wages, inactive history, future assignments, cross-year allocation, rankings, trends and query plan. The others exercise locking, concurrent payments, duplicate prevention, bearer authorization and unchanged expense records.

## Commit and synchronize only after approval

Review untracked files as well as the diff. These pathspecs cover the release files. Include no credentials, local config, APKs or build caches. Verify that the remote and branch match the target repository before pushing.

~~~bash
git fetch origin
git status --short --branch
git log --oneline --left-right origin/mvp-0.4...HEAD
git add -- backend/API_DOCUMENTATION.txt backend/internal/app/workers_integration_test.go \
  backend/internal/workers/{handler,integration_test,service,report,report_handler,report_repository,report_service,report_test}.go \
  docs/README.md docs/modules/workforce.md docs/deployment/workforce.md \
  mobile/android/app/src/main/kotlin/com/sadgurucatering/sadguru_catering/MainActivity.kt \
  mobile/lib/core/network/api_client.dart \
  mobile/lib/features/application_shell/{models/application_tab,screens/application_shell_screen,widgets/application_bottom_navigation}.dart \
  mobile/lib/features/events/screens/event_details_screen.dart \
  mobile/lib/features/workers/controllers/{event_worker_controller,payment_recovery,workforce_controller}.dart \
  mobile/lib/features/workers/models/workforce_report.dart \
  mobile/lib/features/workers/screens/{event_workers,worker_assignment,worker_directory,worker_payment_history,worker_payment,workforce}_screen.dart \
  mobile/lib/features/workers/services/{worker_service,workforce_service}.dart \
  mobile/lib/features/workers/widgets/{payment_recovery_notice,workforce_cards,workforce_display}.dart \
  mobile/lib/localization/{app_en.arb,app_te.arb,app_localizations.dart,app_localizations_en.dart,app_localizations_te.dart} \
  mobile/test/features/application_shell/application_shell_screen_test.dart \
  mobile/test/features/workers/{worker_controller,workforce}_test.dart \
  mobile/test/support/{test_api_client,workforce_fixture}.dart
git diff --cached --check
git diff --cached --stat
git diff --cached
git commit -m "feat: add workforce reports, worker profiles and durable wage payment recovery"
git push origin HEAD:mvp-0.4
~~~

If the remote has diverged, reconcile through review without force pushing. Open a GitHub pull request from mvp-0.4 into main and review the complete branch including the event worker changes. Wait for CI, Android acceptance and approval before merging. Record the approved full merge SHA. Recheck the merged tree before rollout.

## Back up and rebuild on EC2

Use the existing Compose directory, project name, volumes, reverse proxy and production overrides. Keep backend/config/config.toml and secrets out of Git. These commands assume the running backend uses the Compose postgres service and its configured database. Confirm this on the host first. If it uses an external database, use that database's verified backup and migration procedure instead. Do not substitute the checked-in development credentials. Limit inbound access to the intended TLS endpoint and administrative network.

Run the following in one Bash session. Stop on a dirty checkout, an unexpected commit or an unexpected migration version. This rollout assumes the previous event-worker release is already live. If the server is older, review and test its outstanding migrations separately before starting this release.

~~~bash
set -eu
umask 077
test -z "$(git status --porcelain)"
git fetch origin main
read -r -p "Approved main commit SHA " release
test "$(git rev-parse origin/main)" = "$release"
git merge-base --is-ancestor HEAD "$release"
docker compose config --quiet
docker compose ps
previous=$(git rev-parse HEAD)
old_image=$(docker inspect --format '{{.Image}}' "$(docker compose ps -q backend)")
docker image tag "$old_image" "sadguru-backend:before-$previous"
backup="$HOME/sadguru-backups/$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$backup"
printf '%s\n' "$previous" > "$backup/previous-commit"
docker compose exec -T postgres sh -ec 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc' > "$backup/database.dump"
test -s "$backup/database.dump"
docker compose exec -T postgres pg_restore --list < "$backup/database.dump" > "$backup/contents"
grep -q 'TABLE DATA public worker_payments' "$backup/contents"
sha256sum "$backup/database.dump" > "$backup/database.sha256"
verify_schema() {
  version=$(docker compose exec -T postgres sh -ec 'psql -X -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Atc "SELECT version, dirty FROM schema_migrations"')
  test "$version" = '8|f'
}
verify_schema
~~~

Copy the protected backup and checksum to approved encrypted backup storage. Confirm a restore into a separate disposable database before rollout. Keep the previous image until acceptance is complete.

~~~bash
git switch main
git merge --ff-only "$release"
test "$(git rev-parse HEAD)" = "$release"
docker compose config --quiet
docker compose build backend
docker compose up -d --no-deps --wait backend
verify_schema
docker compose ps backend
curl -fsS http://127.0.0.1:8080/api/v1/health
docker compose exec -T frontend nginx -s reload
curl -fsS http://127.0.0.1:3000/api/v1/health
~~~

The API applies pending migrations on startup. The current backend image includes the migrations and API binary. No separate migration binary or down migration is needed for this change. The local health checks should return data.status equal to ok. The frontend Nginx reload refreshes the backend address after container replacement. If a different reverse proxy is in use, refresh that upstream per the host configuration.

### Verify reports without writing production records

Use a short-lived session from the existing login flow and a known worker ID. Run on the host with shell tracing disabled. The token is read silently and passed to curl on stdin. Only response status codes are printed. Repeat for an owner and a supervisor.

~~~bash
set +x
base=http://127.0.0.1:8080/api/v1/workers
test "$(curl -sS -o /dev/null -w '%{http_code}' "$base/summary")" = 401
read -r -p "Existing worker ID " worker_id
[[ "$worker_id" =~ ^[1-9][0-9]*$ ]]
read -rs -p "Bearer token " session_token
printf '\n'
for route in summary directory rankings outstanding events earnings \
  "$worker_id/summary" "$worker_id/events" "$worker_id/payments" "$worker_id/earnings"
do
  status=$(printf 'Authorization: Bearer %s\n' "$session_token" |
    curl -sS -H @- -o /dev/null -w '%{http_code}' "$base/$route?period=all_time")
  printf '%s %s\n' "$route" "$status"
  test "$status" = 200
done
unset session_token
~~~

For an empty workforce check the six company routes and expect a missing worker to return 404. Verify the approved public HTTPS health endpoint before distributing a mobile build.

## Android test build and acceptance

For local development only, connect the test handset to an isolated development backend via USB reverse forwarding. The local build uses this loopback URL. Use a test device or profile with no production app data.

~~~bash
cd mobile
flutter build apk --debug --dart-define=APP_ENV=development \
  --dart-define=API_BASE_URL=http://127.0.0.1:8080/api/v1
adb devices
adb reverse tcp:8080 tcp:8080
adb install -r build/app/outputs/flutter-apk/app-debug.apk
~~~

If the device has a different signing key, stop and choose a clean test profile. Do not uninstall over unresolved payment records. For remote staging, substitute the approved HTTPS staging base ending in /api/v1. The debug output is mobile/build/app/outputs/flutter-apk/app-debug.apk.

- [ ] Switch English and Telugu at 320 px and on a larger handset. Verify all five tabs, the language menu, custom ranges, refresh, empty and error states.
- [ ] As owner register, edit, deactivate and reactivate a worker. Verify the event picker excludes inactive and already assigned workers. Confirm and edit a wage, including zero. Check event history opens the correct workspace.
- [ ] Reproduce the [acceptance fixture](../modules/workforce.md#accounting) on isolated data. Ramesh earns ₹2,000 and ₹3,000, with December payments of ₹500 and ₹1,000 on November and ₹1,000 on December. Suresh earns and receives ₹1,500 in December. Raju has a future ₹1,200 agreement without confirmation. Verify Ramesh leads earnings and worked events with ₹5,000 earned, ₹2,500 paid and ₹2,500 still due to him. Check Suresh and Raju each have zero due.
- [ ] Test each ranking, search, history pagination, trend labels, inactive history, outstanding sort and individual settlement. Verify transaction ID and UUID in history. Confirm Finance is unchanged.
- [ ] As supervisor read reports and verify write controls are absent. Test session expiry and sign in again.
- [ ] In staging simulate a lost response after commit, then a failure before submission. Force-stop the app and reopen each time. Sign in with the original owner and verify history reconciliation or an explicit same-UUID retry. Verify one database payment, no automatic POST, double-tap protection, and no access from another user or backend. Never send money for this test.

**Production release remains gated.** The checked-in Android release build currently uses debug signing. The default API URL uses HTTP and Android currently permits cleartext. Configure the approved production keystore outside Git, disable production cleartext traffic and supply a verified HTTPS API URL. Only after those changes and device acceptance, use the following release command from mobile. Verify the signing certificate against the authorized release certificate before distribution.

~~~bash
read -r -p "Production HTTPS API base ending in /api/v1 " api_base
[[ "$api_base" == https://*/api/v1 ]]
flutter build apk --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL="$api_base"
~~~

The standard release output is mobile/build/app/outputs/flutter-apk/app-release.apk.

## Rollback

Pause payment entry. Reconcile every unresolved intent before reverting mobile clients. For a backend-only rollback on the same host, keep the current database at clean version 8. The prior API must support the same event worker and idempotency schema. From the Compose root, set backup to the protected backup directory created above, then run the following.

~~~bash
previous=$(cat "$backup/previous-commit")
docker image inspect "sadguru-backend:before-$previous" >/dev/null
printf 'services:\n  backend:\n    image: sadguru-backend:before-%s\n' "$previous" > "$backup/rollback.yml"
docker compose -f docker-compose.yml -f "$backup/rollback.yml" up -d --no-deps --no-build --wait backend
docker compose exec -T frontend nginx -s reload
curl -fsS http://127.0.0.1:3000/api/v1/health
~~~

Include the same production override files before the rollback override when applicable. Verify the recorded image, schema and previous payment endpoints. The checkout still references the new version. Record the temporary override and prepare a reviewed Git revert or fix before the next rebuild. Do not drop tables, restore over newer payment records, remove volumes or roll back migration 000008. Database recovery requires a separate reconciliation plan for every write since backup.
