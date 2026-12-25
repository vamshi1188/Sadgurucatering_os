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
