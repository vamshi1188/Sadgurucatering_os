# Mobile Dashboard 2.0 delivery log

Branch `feature/mobile-dashboard-v2` starts from the fetched main `d618bdf`. No local changes were present on the initial `mvp-0.4` worktree. No repository AGENTS.md found. No production access or merge is authorized.

## Scope and acceptance

- Replace only the mobile overview. Keep five tabs, four owner actions, accessible English and Telugu screens, independent refresh and error handling. Include operations, calendar, event navigation, workforce and detailed financial trends with equivalent elapsed comparisons in India.
- Keep regular workers and introduce one anonymous serving group per event. Include each wage once, with estimates identified. Keep actual payment dates separate from allocation to wages.
- Capture explicit Me or Dad for new mobile manual expenses. Leave legacy data unclassified. Only personal expenses and actual personal wage payments generate claims. Require owner access, immutable settlements, exact allocations, idempotency, concurrency controls, statements and exports. Keep private claims off the dashboard.
- Preserve authentication, recovery and React contracts. No alerts, scheduling times, individual serving profiles or production changes. Verify the ₹80,000 journey (₹37,200 cost, ₹42,800 profit, ₹28,200 claims then ₹23,200 after reimbursement), regression suites, database upgrades, Android, CI, branch safety and release instructions.

## Checkpoints

1. Inspected Git, schema 9, CI, Flutter and Docker. Fetched main and branched. Started a disposable PostgreSQL 17 Docker container on a random loopback-only port with dedicated empty databases. Flutter 3.47.5 is installed. `flutter doctor` reports some missing Android licenses, `adb devices -l` and `flutter devices` found no Android device. No configured emulator, no /dev/kvm. The Gradle release build uses debug signing. Release signing and physical verification remain blocked.
2. Agreed module contracts. Migration 10 provides payer identities and serving groups, migration 11 records expense metadata and the owner ledger. Neither applied yet. Parallel work is in progress on these features and the Flutter dashboard.

**Next action** Implement dashboard reads and authenticated router wiring, then exercise both migrations and the cross-module journey. Remaining verification includes all test suites, APK, Docker checks, documentation, push, PR and CI review.

## Schema and service checkpoint

- `d097a62` baseline, `cfa10a2` serving groups, dual cost sources and payment funding, `c5eb3ff` owner claims, history and allocation ledger. Both migrations applied on disposable PostgreSQL 17. `go run ./cmd/migrate up` and a direct schema query returned version 11, dirty false.
- The isolated worker race suite and owner ledger tests passed. `go test -count=1 ./internal/app ./internal/finance/... ./internal/events ./internal/router` passed after correcting the regular wage ID assertion for migration 10's even IDs. React `npm run lint`, `npm test` (24 passed), `npm run build` passed without frontend changes.
- A Samsung SM-S931B became authorized on ADB after initial inspection. The original package is installed. Use `.dashboardqa` and USB reverse forwarding to loopback for verification. No release key is configured.
- Next verify the dashboard queries, API journey, schema upgrade, mobile, CI and delivery steps. The debug APK and physical verification are pending.

## Integrated checkpoint, 25 December

- Pushed `1313c79`, `aa83b20`, `73430db`, `a8ebb6c`, `a1791cf`. [Consolidated PR 38](https://github.com/vamshi1188/Sadgurucatering_os/pull/38) targets main. Event and transaction reads, calendar and owner workflows integrated. The authenticated journey asserted ₹42,800 profit after reimbursement and protected deletion. The PostgreSQL date cast on the upcoming schedule was corrected.
- Restarted the disposable PostgreSQL container, generated separate loopback config and connected the Samsung using ADB reverse. Both packages are present. The QA app launched and login reached the development API. The first device run tapped the page heading instead of submitting the event. The test now targets the button.
- `62078e8` verifies historical upgrade 8 → 9 → 11 and rollback guards. Isolated Compose passed health, proxy, login, six reads, logout and backup restoration. `1382bf3` preserves export modes and tests event ranking. Flutter format, analysis and all 357 tests passed after fixing one lazy widget finder and three lint findings.
- `bc95329` adds controlled historical and calendar tests and fixes all-time workforce dates. `8707022` documents API semantics. `5884799` supplies the disposable backend for CI mobile tests. Next complete the physical workflow and final regression on the updated commit, inspect CI, document the handoff and verify branch safety.

## Samsung and accounting checkpoint

- `4df0dcd` documents migration and deployment. `723d47c` fixed late 401 responses, stale workspace selection, disposal and event dates. The phone returned midnight timestamps for event dates, so mobile now handles both date and timestamp strings. Keyboard dismissal and precise control finders were required to automate the physical screen.
- Local `go test -count=1 ./...` and `go test -race -count=1 ./...` both passed on isolated PostgreSQL with 170 top-level tests and 367 results including subtests, zero skips. Formatting, vet, API and migration builds passed. The 43 focused lifecycle/contract tests passed.
- The physical Samsung Android 17 run passed in 65 seconds. All four shortcuts, mobile expense entry, serving setup, confirmation, ₹3,200 payment, owner statement and ₹5,000 reimbursement, Telugu rendering and PDF, calendar navigation, ranking queries, supervisor access and logout ran over USB. Regular assignment and final payments used the app's own Dart services. The event reconciled ₹37,200 cost and ₹42,800 profit. Me ₹8,200 and Dad ₹15,000 after reimbursement became ₹8,200 and ₹20,000 after Dad paid regular wages. The remaining ₹4,000 serving payment used business funds. No external payments or sharing occurred.
- Next extend physical checks to controlled historical periods and calendar filtering. Rebuild the normal QA APK after the test APK, then complete release documentation, branch checks and CI verification.

## Extended Android verification checkpoint

- Extended Samsung physical-device integration test passed in 73 seconds.
- Android debug APK built and installed successfully.
- Dart integration test analysis passed.
- Flutter analysis passed without issues.
- Dart formatting and Git whitespace checks passed.
- Isolated PostgreSQL container and backend health verified.
- USB reverse connection remains functional.
- Production application and business database remain untouched.
- Remaining work: normal QA APK installation, financial retry safety,
  production security review, final regression and release preparation.
