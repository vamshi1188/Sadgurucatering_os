# Workers

Open **Dashboard → Events → Workers → Finance → Settings** in the bottom navigation. Workers is the third tab and needs no selected event. Owners can register workers, edit details or change the active switch. Inactive profiles retain history and cannot receive new assignments. Supervisors have read access. Assign and confirm wages through **Event Workspace → Workers**. The event picker still requests the legacy active directory.

The dashboard opens on this month. The main amounts show confirmed earnings, amounts already allocated and what is still due for the selected events. The next rows show payment-date cash, lifetime debt, registered workers and covered events. Expand **Report details** for global active/inactive counts and the rest of the period metrics. Pull down to refresh. A failed refresh keeps the previous report with a warning. Changing the dates clears the prior figures.

- **Worker directory** searches names, phones and roles. Open a worker for registration details, overview, event history, payment history or trends. Event history links back to the workspace.
- **Outstanding wages** lists confirmed balances. Choose **All Time** for every debtor including inactive workers. Choose **View unpaid assignments** to review individual balances. Owners can open **Record payment** for one assignment at a time.
- **Top workers** compares one selected measure. Choose 5, 10, 20 or All with Load More. These are financial and event counts, with no performance assessment.
- **Recent activity** orders assignments on selected events by latest assignment change or recorded payment. This is a current view of assignments, not an immutable change log.
- **Unconfirmed wages** lists proposed amounts separately. Open the event to confirm. A zero confirmed wage remains a confirmed assignment.
- **Earnings trends** show exact rupee figures and two bars per date bucket, one for confirmed earnings and one for cash paid. Profiles use the same periods, with payments filtered by payment date.

## Accounting

The sources are `workers`, `events`, `event_workers` and `worker_payments`. No new table, stored balance, index or migration is required. Clean version 8 is the expected schema for this revision. Existing worker, event-date and assignment/payment indexes remain in place. The isolated EXPLAIN ANALYZE test covers the aggregate plan on a small fixture. This does not establish production-scale latency.

All amount calculations use PostgreSQL NUMERIC. The API returns two-place decimal strings in INR. Flutter groups digits as Indian rupees without converting the amounts to floating point. Only bar lengths use floating point.

Select assignments by inclusive event date. Sum each assignment's payments before joining them to its wages. Confirmed earnings sum non-null earned wages, including zero. Only confirmed assignments create a liability. Current due equals earned minus **all** payments for that assignment, even those paid outside the selected dates. A past event period therefore shows current settlement. It cannot reconstruct a historical closing balance. The average uses confirmed assignments, including confirmed zeroes. Worked counts use confirmed assignments dated today or earlier in India. This is a proxy because there is no attendance model. A confirmed future wage contributes to confirmed amounts and assignment counts but the event does not count as worked yet.

Cash totals and payment history select payment dates independently, across every payment method. Cash refers to money already paid by any method. These records do not initiate transfers.

| Acceptance fixture | Earned | Allocated to selected events | Current due | Paid by payment date | Lifetime due |
| --- | ---: | ---: | ---: | ---: | ---: |
| November 2026 | ₹2,000 | ₹1,500 | ₹500 | ₹0 | ₹2,500 |
| December 2026 | ₹4,500 | ₹2,500 | ₹2,000 | ₹4,000 | ₹2,500 |
| All time | ₹6,500 | ₹4,000 | ₹2,500 | ₹4,000 | ₹2,500 |

Dashboard, Finance, event financials and Profitability still read `event_income` and `event_expenses`. They include manually entered labour expenses. They do not directly include worker payments or liabilities. Automatic posting requires a decision on expense recognition and reconciliation of existing manual entries to prevent double counting.

## Report API

Each path below is a GET relative to `/api/v1/workers`. Use the existing opaque bearer token. Active owners and supervisors can read these reports. Only owners can write via the existing worker, assignment, wage and payment routes. Each report uses its own repeatable-read, read-only transaction. Separate HTTP requests and successive pages may reflect intervening writes. Refresh after changes.

| Path | Result | Additional supported parameters |
| --- | --- | --- |
| `/summary` | Workforce summary | None |
| `/directory` | Worker page including registered workers with no activity | search, filter, sort, pagination |
| `/rankings` | Ranked worker page, including inactive workers with a positive selected measure | sort, pagination |
| `/outstanding` | Worker page with positive current due for selected events | search, sort, pagination |
| `/events` | Workforce assignment page for recent and unconfirmed activity | filter, sort, pagination |
| `/earnings` | Workforce trend | None |
| `/{id}/summary` | Individual summary with worker profile | None |
| `/{id}/events` | Individual assignment page | filter, sort, pagination |
| `/{id}/payments` | Individual payment page, payment date then transaction ID descending | pagination |
| `/{id}/earnings` | Individual trend | None |

These routes leave `GET /api/v1/workers?search=...&active_only=true` and `GET /api/v1/workers/{id}` unchanged. The directory report adds pagination and period metrics without changing the picker array response.

- All routes accept `period` with `this_week`, `last_week`, `this_month` (default), `last_month`, `this_year`, `last_year`, `all_time` or `custom`. Use calendar months and years in Asia/Kolkata and Monday through Sunday for weeks. Only custom accepts and requires both `from` and `to` as YYYY-MM-DD with from ≤ to. For example, `/summary?period=custom&from=2026-11-01&to=2026-11-30`.
- Pages accept `page` starting at 1 and `page_size` from 1 through 100, default 20. `search` is a literal substring of name, phone or default role, up to 150 characters. Name and role are case-insensitive.
- Directory `filter` accepts `all` (default), `active`, `inactive`, `earned` (positive earnings), `outstanding` or `unconfirmed`. Directory `sort` accepts `name` (default), `earned`, `worked`, `allocated` or `outstanding`.
- Rankings `sort` accepts `earned` (default), `worked` (distinct events), `cash`, `allocated`, `outstanding` or `average`. The outstanding report accepts `outstanding` (default) or `oldest`. Measures descend. Dates for oldest ascend. Worker ties resolve by lowercase name then ascending ID.
- Both event routes support `filter=all` (default), `unconfirmed` or `outstanding` and `sort=date` (default) or `recent`. Both dates and assignment ID descend. Only the documented parameters are accepted once each.

### Response fields

Success is `{"data": ...}`. All reports return `period`, `from` and `to` with null date bounds for all time. Pages contain `items` and `pagination` with `page`, `page_size`, `total` matching rows and `total_pages`. Empty pages have an empty array. Summary and worker rows share the following fields.

| Fields | Meaning |
| --- | --- |
| `assigned_events`, `worked_events` | Distinct events assigned and worked |
| `assigned_workers`, `worked_workers` | Distinct workers assigned and qualifying as worked |
| `assignments`, `confirmed_assignments`, `unconfirmed_assignments` | Assignment rows, rows with earned wage and rows without earned wage |
| `agreed_wages`, `unconfirmed_agreed_wages` | All agreed wages and the subset awaiting confirmation |
| `earned_wages`, `allocated_paid_amount`, `outstanding_amount` | Confirmed earnings, allocated payments and current liability on selected assignments |
| `cash_paid_in_period`, `all_time_outstanding_amount` | Payment-date total and current liability across all dates |
| `average_earned_wage`, `highest_earned_wage` | Mean rounded to paise and maximum per confirmed assignment. Empty aggregates return 0.00 |
| `unpaid_assignments`, `partial_assignments`, `oldest_outstanding_date` | Positive balances with no payment or with some payment, and earliest event date with a balance or null |

- Summaries include global `total_workers`, `active_workers` and `inactive_workers`. Individual summaries and worker rows include `worker` with `id`, `name`, optional `phone` and `default_role`, `active`, `created_at` and `updated_at`. Ranking rows add a one-based `rank` across pages.
- Event items include assignment `id`, `worker_id`, `worker_name`, `work_role`, `agreed_wage`, nullable `earned_wage`, allocated `paid_amount`, nullable `pending_amount`, `payment_status` (not_confirmed, unpaid, partial, paid), nullable `notes`, `created_at`, `updated_at`, `event_id`, `event_title`, `event_date`, `venue`, `event_status` (upcoming, running, completed) and `last_activity_at`.
- Payment items include transaction `id`, assignment `event_worker_id`, `event_id`, `event_title`, `amount`, `payment_date`, `payment_method` (cash, upi, bank_transfer, other), nullable `payment_reference`, UUID `request_id`, nullable user ID `recorded_by` and recording timestamp `created_at`. Timestamps use RFC 3339. Business dates use YYYY-MM-DD.
- Trends have `interval` and ascending `items` with bucket `start`, `earned_wages` and `cash_paid_in_period`. Intervals are day for up to 62 inclusive days, month for longer periods or all time, and year when the date difference exceeds 1,826 days. Bounds clip activity before aggregation. Calendar buckets start on the first day of their interval. Missing buckets are zero-filled. All time spans the first through last confirmed earning or payment, or an empty list.

Errors follow `{"error":{"code":"INVALID_REQUEST","message":"..."}}`. Invalid options, duplicates and malformed dates return 400 INVALID_REQUEST. Missing, expired or revoked credentials return 401 UNAUTHORIZED. Unsupported roles or supervisor writes return 403 FORBIDDEN. A pending mandatory password change returns 403 PASSWORD_CHANGE_REQUIRED. Invalid IDs, missing workers and unmatched routes return 404 NOT_FOUND. Unsupported owner methods return 405 METHOD_NOT_ALLOWED. Database failures return 500 INTERNAL_ERROR without database details. Existing mutation conflicts use 409 CONFLICT.

## Recovering a payment record

One unresolved payment at a time is allowed on this installation for each owner ID and API base URL. Before submitting, the app saves the original UUID, assignment ID, decimal amount, payment date, method and reference in secure storage and reads them back. Android uses a separate namespace with reset-on-error disabled. An Android background method channel commits the plugin's pending preferences writes before dispatch. Recheck the names and persistence behavior against the locked flutter_secure_storage 11.2.0 implementation when upgrading the plugin.

After a timeout, **do not pay the worker again**. Sign back in as the same owner against the same backend. The app checks `GET /api/v1/event-workers/{assignmentId}/payments` for the UUID and verifies the payload and recorder. If unresolved, open **Review payment**. Check history or explicitly retry the identical record. The only write is the existing `POST /api/v1/event-workers/{assignmentId}/payments`. A retry first checks history again. The server locks the assignment, checks UUID idempotency before its balance, and rejects overpayment. No background payment submissions occur.

Logout and session expiry retain the intent. A verified success or a definitive validation or balance rejection reconciled with history releases the slot. Mismatches, storage failures and unknown outcomes require review. A failed report refresh after saving does not resubmit the payment. Coordinate operators across devices, since separate UUIDs cannot identify two independently entered records for the same real-world payment. Never clear app data, uninstall, change backend URLs or downgrade with unresolved records. The journal is installation-local and cannot recover lost devices or cleared storage. Consult the assignment ledger and payment reference before further entries if the device is lost.

See [verification and EC2 rollout](../deployment/workforce.md).
