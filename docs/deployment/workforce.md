# Workforce, Dashboard and Events V2 rollout

This guide is for the release operator. Run local verification against synthetic data. The EC2 steps require explicit production authorization and a reviewed main commit. Keep the existing database, Compose project, overrides, proxy configuration and secrets. See the [operator guide](../modules/workforce.md).

## Migration path

Use the single row in `schema_migrations` for version and dirty state. `schema_metadata` contains older application metadata.

| Starting state | Action |
| --- | --- |
| New empty database | Apply every migration from the release image and bootstrap the owner in private configuration. |
| Clean 8 | Review manual labour expenses for possible duplicate historical costs before enabling wage recognition. Rehearse 9 through 13 in order. |
| Clean 9 | Rehearse 10 through 13. |
| Clean 10 | Rehearse 11 through 13 and verify no personal payments were accepted during an interrupted rollout. |
| Clean 11 | Rehearse 12 and 13. |
| Clean 12 | Rehearse 13 with existing income and expenses. |
| Clean 13 | Verify the release matches the schema. Running up again is safe. |
| Dirty, missing cursor on populated database, earlier than 8 or newer than this release | Stop. Investigate the actual schema and migration history on a restored copy. Never force a version. |

Migration 9 adds addresses, soft removal, current assignments and the wage-aware expense view. Migration 10 introduces two payer codes, serving groups, group history and payments. Regular and serving synthetic expense IDs use separate negative ranges. Migration 11 adds expense attribution, personal claims, allocations, reversals and idempotency records. Existing expenses and payments retain their unknown payers. Migration 12 adds durable income request identities, including tombstones for deleted income, without rewriting existing income.

Migration 13 replaces both event finance cascades with validated restrictive foreign keys. The two ALTER TABLE statements take locks during validation. Budget a write pause and rehearse with representative table sizes. Confirm the constraints on a restored copy before opening access to either client. Existing clients that request deletion of a linked event now receive HTTP 409.

Keep writes paused across all new migrations. The trigger for personal payment claims arrives in 11. If upgrading a database that has already used 10, reconcile any non-null payment payers against claims before opening access. Historical manual labour expenses are never automatically removed. Investigate duplicates with the owner.

## Local verification

Use Bash, Docker, Go, Flutter and an Android SDK. Run in a clean checkout from the repository root. Use a private configuration based on `backend/config/config.example.toml` for Compose. Set the migration path to `/app/migrations` inside the container. Never reuse production configuration or credentials. For the Flutter HTTP health test start a separate isolated development API on loopback port 8080 or substitute its actual port.

~~~bash
(
  set -euo pipefail
  cd backend
  export POSTGRES_PASSWORD="$(openssl rand -hex 24)"
  db=$(docker run --rm -d -e POSTGRES_PASSWORD -p 127.0.0.1::5432 postgres:17-alpine)
  trap 'docker stop "$db" >/dev/null' EXIT
  for i in {1..45}; do
    if docker exec "$db" pg_isready -q -h 127.0.0.1 -U postgres; then break; fi
    sleep 1
  done
  docker exec "$db" createdb -U postgres sadguru_workers_test
  docker exec "$db" createdb -U postgres sadguru_workers_api_test
  host=$(docker port "$db" 5432/tcp)
  export WORKERS_TEST_DATABASE_URL="postgres://postgres:$POSTGRES_PASSWORD@$host/sadguru_workers_test?sslmode=disable"
  export WORKERS_API_TEST_DATABASE_URL="postgres://postgres:$POSTGRES_PASSWORD@$host/sadguru_workers_api_test?sslmode=disable"
  test -z "$(gofmt -l .)"
  go test -count=1 ./...
  go test -race -count=1 ./...
  go vet ./...
  go build ./cmd/api
  go build ./cmd/migrate
)
(
  set -eu
  cd mobile
  flutter pub get --enforce-lockfile
  flutter gen-l10n
  dart format --output=none --set-exit-if-changed lib test
  flutter analyze
  flutter test --dart-define=API_BASE_URL=http://127.0.0.1:8080/api/v1
)
docker compose config --quiet
~~~

With the database URLs unset the Go integration tests skip. `TestWorkforceUpgrade` exercises the 8 → 9 → 11 → 12 → 13 path with historical transactions, rollback guards and a clean round trip without new data. `TestDashboardAccountingJourney` uses authenticated HTTP against a freshly migrated schema. The owner and wage tests cover concurrent allocations, duplicate payments, conflicting retries and dated balances. The test databases require empty public schemas. Do not point these variables at application databases.

## Back up and rehearse restoration

On EC2, verify the service and database identity first. The commands below assume the backend uses the existing Compose PostgreSQL service. If it uses an external database, use its verified backup and restore procedure. Confirm `backend/config/config.toml` has a valid application connection, strong bootstrap credentials and the absolute migration path. Never distribute this file or copy it into an image.

In one Bash session, capture the approved revision, previous image and current database state. Pause writers and reconcile unresolved payment requests before taking the final backup. Keep the secure token and recovery storage intact on devices.

~~~bash
set -euo pipefail
set +x
umask 077
test -z "$(git status --porcelain)"
git fetch origin main
read -r -p "Approved main commit SHA " release
test "$(git rev-parse origin/main)" = "$release"
git merge-base --is-ancestor HEAD "$release"
docker compose config --quiet
docker compose ps
schema_state() {
  docker compose exec -T postgres sh -ec 'psql -X -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Atc "SELECT version,dirty FROM schema_migrations"'
}
before=$(schema_state)
printf 'Current schema %s\n' "$before"
case "$before" in
  '8|f'|'9|f'|'10|f'|'11|f'|'12|f'|'13|f') ;;
  *) exit 1 ;;
esac
previous=$(git rev-parse HEAD)
old_image=$(docker inspect --format '{{.Image}}' "$(docker compose ps -q backend)")
docker image tag "$old_image" "sadguru-backend:before-$previous"
backup="$HOME/sadguru-backups/$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$backup"
printf '%s\n' "$previous" > "$backup/previous-commit"
printf '%s\n' "$before" > "$backup/schema-state"
docker compose exec -T postgres sh -ec 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc' > "$backup/database.dump"
test -s "$backup/database.dump"
docker compose exec -T postgres pg_restore --list < "$backup/database.dump" > "$backup/contents"
grep -q 'TABLE DATA public worker_payments' "$backup/contents"
(cd "$backup" && sha256sum database.dump > database.sha256)
~~~

Copy the protected backup and checksum to approved encrypted storage. Confirm the backup can be restored to a fresh database on an isolated host with compatible PostgreSQL binaries and an empty target owned by the restore role. Keep it disconnected from production applications and payment workflows. Use a protected PostgreSQL service definition specific to that isolated target and stop if its identity differs.

~~~bash
(cd "$backup" && sha256sum -c database.sha256)
export PGSERVICE=sadguru_isolated_restore
test "$(psql -XAtc 'SELECT current_database()')" = sadguru_restore_drill
pg_restore --single-transaction --exit-on-error --no-owner --no-privileges \
  --dbname=sadguru_restore_drill "$backup/database.dump"
psql -X -v ON_ERROR_STOP=1 -c 'SELECT version,dirty FROM schema_migrations' \
  -c 'SELECT count(*), sum(amount) FROM event_expenses' \
  -c 'SELECT count(*), sum(amount) FROM event_income' \
  -c 'SELECT count(*), sum(amount) FROM worker_payments'
unset PGSERVICE
~~~

Compare counts, sums, assignment statuses and approved samples against the backup source. Apply the release to this isolated copy first. Confirm unchanged recorded payments, no new personal claims for historical unknown payers, correct event profits and clean migration state. Check serving payments, pending claims and settlements when present in the source.

## Apply the approved release

Only continue after the restore rehearsal succeeds. Return to the EC2 shell, verify writers are still paused and the schema has not changed. Use the approved release and the existing production overrides.

~~~bash
test "$(schema_state)" = "$before"
git switch main
git merge --ff-only "$release"
test "$(git rev-parse HEAD)" = "$release"
docker compose config --quiet
docker compose build backend frontend
docker compose up -d --no-deps --wait backend
test "$(schema_state)" = '13|f'
protected=$(docker compose exec -T postgres sh -ec 'psql -XAt -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' <<'SQL'
SELECT count(DISTINCT conrelid) FROM pg_constraint
 WHERE confrelid='events'::regclass AND contype='f'
   AND confdeltype='r' AND convalidated
   AND conrelid IN ('event_income'::regclass, 'event_expenses'::regclass,
                    'event_workers'::regclass, 'serving_groups'::regclass, 'owner_claims'::regclass);
SQL
)
test "$protected" = 5
docker compose ps backend
curl -fsS http://127.0.0.1:8080/api/v1/health
docker compose up -d --no-deps --wait frontend
curl -fsS --retry 5 --retry-connrefused http://127.0.0.1:3000/api/v1/health
~~~

The API applies migrations before accepting traffic. The image also provides `/app/migrate up` for isolated verification with an explicitly supplied `DATABASE_URL`. The command does not infer its target from the API config. Do not run separate concurrent migrations. Verify both API and proxy health return `data.status` equal to `ok`. Verify the approved public HTTPS endpoint.

### Read-only acceptance

Run with an existing owner session and then a supervisor session. Keep shell tracing disabled. The owner statement must return HTTP 200 for the owner and 403 for the supervisor. Check representative regular worker, serving group, expense and day totals against the reviewed snapshot. Do not create test data in production.

~~~bash
set +x
base=http://127.0.0.1:8080/api/v1
test "$(curl -sS -o /dev/null -w '%{http_code}' "$base/dashboard/analytics")" = 401
read -r -p "Expected role (owner/supervisor) " role
[[ "$role" == owner || "$role" == supervisor ]]
read -rs -p "Bearer token " session_token
printf '\n'
for route in dashboard/analytics dashboard/calendar dashboard/workforce dashboard/upcoming \
  workers/summary workers/rankings serving/report finance/summary owners/statement
do
  status=$(printf 'Authorization: Bearer %s\n' "$session_token" |
    curl -sS -H @- -o /dev/null -w '%{http_code}' "$base/$route")
  printf '%s %s\n' "$route" "$status"
  if [[ "$route" == owners/statement && "$role" == supervisor ]]; then
    test "$status" = 403
  else
    test "$status" = 200
  fi
done
unset session_token
~~~

## Android acceptance

Use a loopback-only development backend and a fresh isolated fixture. Supply the actual local port. Verify the APK targets `com.sadgurucatering.sadguru_catering.dashboardqa` and select the authorized device. If Android rejects the signing certificate, stop without uninstalling or clearing application data.

~~~bash
cd mobile
adb devices -l
read -r -p "Authorized test device serial " serial
read -r -p "Loopback development port " port
flutter build apk --debug --dart-define=APP_ENV=development \
  --dart-define=API_BASE_URL="http://127.0.0.1:$port/api/v1"
adb -s "$serial" reverse "tcp:$port" "tcp:$port"
adb -s "$serial" install -r --user 0 build/app/outputs/flutter-apk/app-debug.apk
adb -s "$serial" shell am start -n com.sadgurucatering.sadguru_catering.dashboardqa/com.sadgurucatering.sadguru_catering.MainActivity
~~~

For a live Flutter service check against the isolated Go instance, use the private QA file described below. Run from `mobile/`. This test creates and deletes only its own temporary event.

~~~bash
read -r -p "Private QA JSON file path " qa_defines
flutter test test/integration/live_events_test.dart \
  --dart-define=APP_ENV=development \
  --dart-define=API_BASE_URL="http://127.0.0.1:$port/api/v1" \
  --dart-define-from-file="$qa_defines"
~~~

The automated journey in `mobile/integration_test/dashboard_journey_test.dart` requires an empty test event list and temporary active accounts `admin` and `qa_supervisor` with the corresponding roles. Set `QA_OWNER` and `QA_SUPERVISOR` in a private Dart define JSON file outside the repository. Use one-time test passwords only. The integration APK contains these test values, so build and reinstall the standard debug APK afterwards.

~~~bash
read -r -p "Private QA JSON file path " qa_defines
flutter test -d "$serial" integration_test/dashboard_journey_test.dart \
  --dart-define=APP_ENV=development \
  --dart-define=API_BASE_URL="http://127.0.0.1:$port/api/v1" \
  --dart-define-from-file="$qa_defines"
~~~

- Verify English and Telugu, enlarged text, calendar, navigation, independent refresh and all four owner shortcuts. Verify supervisor read access with private finance controls absent.
- Record ₹80,000 income, personal expenses of ₹10,000 and ₹15,000, ₹5,000 confirmed regular wages and nine serving assignments at ₹800. Confirm ₹37,200 costs and ₹42,800 profit. Record ₹3,200 paid by Me against the group. Verify ₹4,000 still due, ₹13,200 owed to Me and ₹15,000 to Dad. A ₹5,000 reimbursement leaves ₹23,200 combined owner debt and unchanged profit. Check month-end carry-forward, a regular payment funded by Dad, group settlement and event rankings.
- Simulate lost responses in staging. Check recovery after restart with the same user, backend and UUID, no automatic POST and only one recorded payment. Never send real money.
- Remove the QA tunnel when testing is over with `adb -s "$serial" reverse --remove "tcp:$port"`.

The debug output is `mobile/build/app/outputs/flutter-apk/app-debug.apk`. Release builds now require private signing configuration and production mode with an explicit HTTPS API URL; the main Android manifest disables cleartext. Only the separate QA debug variant allows local development HTTP. No domain or certificate is provisioned by this code.

### Production security prerequisites

- Confirm the deployed HTTPS hostname, public certificate chain and renewal, and that `/api/v1/health` returns `data.status=ok` through that hostname without redirects. Never use certificate-verification bypasses.
- Restrict direct access to PostgreSQL (5432), backend (8080), and development proxy (3000). Verify effective EC2 security groups, Docker published ports, host firewall, and proxy routing; keep any required internal ports private. Default Compose credentials and bindings are for development, not production. Do not replace a live password without a coordinated credential rotation and backup.
- Inspect the certificate of the existing installed production APK before deciding how to sign the next release. A different certificate cannot update the existing package normally. Do not uninstall, clear data, or overwrite recovery storage to work around signature errors. If a trusted signing-key migration is needed, plan it separately.
- Store approved release credentials outside Git in the ignored `mobile/android/key.properties` file, with permissions 0600, referencing a protected keystore by absolute path. Set `storeFile`, `storePassword`, `keyAlias`, and `keyPassword` privately. Never paste these values into chat or commands that record passwords in history. Back up the approved key securely.
- Build with `flutter build apk --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://<approved-host>/api/v1` after replacing the placeholder. Choose a build number higher than the installed version; inspect actual APK version first. Verify the APK signature with `apksigner verify --verbose --print-certs`, compare the certificate digest to the approved update certificate, and test in an isolated release environment before distribution.
- Test all unresolved financial record recovery flows after the final build; use an isolated API and disposable data. A normal QA build does not prove production signing or TLS readiness.

## Failure and rollback

Stop writes on a migration or reconciliation failure. Save the schema state, image and commit identifiers and a protected incident backup. Never force a dirty cursor, remove volumes, erase intent storage or restore over newer payments. A failed down migration may mark the cursor dirty even when data loss was prevented.

Version 13 refuses to restore cascades when any event exists. Keep its protections in place during application rollback. Version 12 refuses a downgrade when income retry history exists. Version 11 refuses a downgrade after attribution or claims exist. Version 10 refuses to discard serving groups or payment funding and audit history. Version 9 protects addresses and soft removals. The previous API image may lack newer migration sources, and older clients cannot record the new payer information. Keep the database at its highest clean version. Prefer a reviewed forward fix. Only revert application code after verifying compatibility and migration startup on the restored copy. If database recovery is unavoidable, restore separately, reconcile every write after the backup and obtain operator approval before switching traffic.
