# Mobile Dashboard 2.0 API

Use the existing bearer session and prefix each path with `/api/v1`. The backend needs migrations 10 and 11. Successful reads return HTTP 200 and a `data` envelope. Monetary values are exact INR decimal strings, percentages are decimal strings or null, counts and IDs are numbers, and business dates use inclusive `YYYY-MM-DD` bounds.

Owners and supervisors can read dashboard, workforce, serving and event financial data. Only owners can mutate records or use any `/owners` route. Supervisors cannot read payment payer attribution. Expect HTTP 400 for invalid inputs, 401 for invalid sessions, 403 for insufficient permissions or a required password change, 404 for missing resources and 409 for conflicts. Errors contain `error.code` and `error.message`. Preserve the last good result with an explicit stale indicator if a refresh fails.

## Dashboard

Each dashboard response is one database snapshot. Separate reads can reflect intervening writes. Query keys must occur once. Omit unused keys.

### GET /dashboard/analytics

`period` accepts `today`, `yesterday`, `this_week`, `last_week`, `this_month` (default), `last_month`, `this_year`, `last_year`, `financial_year`, `all`, or `custom`. Only `custom` takes `from` and `to`, both required and within 1900–2100. Current periods include today in Asia/Kolkata. Weeks start on Monday and the Indian financial year starts on April 1. Completed historical periods use complete weeks, months or years.

| Query | Meaning |
| --- | --- |
| `basis=event` (default) | Attribute all income and manual expenses to the event date. Include one wage cost per current regular assignment and one per serving group. Use confirmed earnings when available, otherwise the agreed estimate. Actual wage payments and reimbursements add no event cost. |
| `basis=transaction` | Attribute income to its Indian entry date, manual expenses to their expense date or Indian entry date for legacy records, and actual wage payments to their payment date. The difference is recorded activity. It cannot establish a verified bank balance or customer receivables. Reimbursement transfers and estimated wages are excluded. |
| `compare=wow` | Monday through today versus the same weekdays last week. Use `period=last_week` for the previous two full weeks. |
| `compare=mom` | First of this month through today versus the corresponding prior month, capped at the last available day. Use `period=last_month` for two complete months. |
| `compare=yoy` | The selected range versus the same calendar dates one year earlier, clamping leap day to February 28 where needed. With the default period, December 1–24 compares to December 1–24 in the prior year. |

Without `compare`, the previous period follows the selected granularity. A custom range uses the immediately preceding range of equal duration, or accepts `compare=yoy`. All time has no previous period. Use the returned dates when labeling comparisons.

- `current` and `previous` contain `from`, `to`, `records`, `income`, `expenses`, `profit`, `margin` and `estimated`. Profit is income minus expenses. Margin is null at zero income. The estimate is an included wage amount. A negative result represents a loss under the event basis.
- `change` contains signed `income`, `expenses`, `profit` differences and corresponding `income_percent`, `expenses_percent`, `profit_percent` fields. Percent change is 100 times the difference divided by the previous value, or null for a zero or negative denominator. Both `change` and `previous` are null for all time.
- `bucket` is `day` for up to 63 inclusive days, `month` for up to 1,461 days and `year` beyond that. `trend` contains ascending calendar bucket starts in `date`, with `records`, `income`, `expenses` and `profit`. Totals are clipped to the selected dates. Empty intervals within a populated series are zero-filled. No records returns an empty array.

### GET /dashboard/workforce

Accepts the same period and custom bounds as analytics. `events` counts distinct events with assignments. `active_workers` counts currently active registrations globally. `unique_workers` counts regular workers with confirmed earnings for a selected event dated today or earlier. `regular_assignments` counts assignments and `serving_assignments` sums anonymous headcounts. `unconfirmed` sums unconfirmed regular assignments and unconfirmed serving headcounts.

`regular_wages` plus `serving_wages` equals `labour_cost`, also equal to `confirmed` plus `estimated`. `allocated` includes all payments against the selected events’ wages, including payments made later. `outstanding` equals confirmed minus allocated. `settled_percent` is null without positive confirmed wages. `paid_in_period` independently sums payments by payment date, even when the event falls outside the range. All-time `from` and `to` cover both event and payment dates.

### GET /dashboard/calendar

Use equal `from` and `to` for today or one selected date. Send a whole month for calendar markers, or another range up to 366 inclusive days. Omit both dates for a paged event picker across all dates. Optional filters are `status=upcoming|running|completed`, `staff=assigned|unassigned|regular|serving|repeat`, `future=true` to exclude dates before today and completed events, and `q` for a literal case-insensitive title or venue substring up to 255 characters. Use `offset` (0–1,000,000) and `limit` (1–100, default 25).

The `events` page is ordered by event date and ID. Each entry contains event fields including `id`, `title`, `venue`, `event_date`, `guest_count`, `status`, `regular_assignments` and `serving_assignments`. Open the existing workspace by event ID. The full filtered interval supplies `days` markers with `date`, `events` and `guests`, plus `total`, `upcoming`, `running`, `completed`, `guests`, `assigned`, `unassigned`, `regular_assignments`, `serving_assignments`, `unique_workers` and `repeat_workers`. Without date bounds, `days` is empty. Repeat counts indicate multiple same-day assignments. Status refers to the current status of scheduled events. The system does not infer conflicts or transition times.

### GET /dashboard/upcoming

No parameters. `tomorrow`, `week` and `month` each provide event and guest counts for the next 1, 7 and 30 days beginning tomorrow, excluding completed events. `days` contains the next seven dates including empty days.

## Finance compatibility

- `GET /finance/summary?basis=event` selects by Indian event date and uses month to date for `this_month`. It retains `today`, `last_30_days`, `custom`, `all_time`, `page` and `page_size`. Omitting `basis` preserves the original UTC entry timestamp filter with synthetic wages on event dates. Use dashboard transaction analytics for dated payment activity.
- `GET /events/{id}/financials`, `GET /dashboard/summary` and the finance report all use the shared wage-inclusive expense view. Manual expense IDs are positive. Synthetic negative even IDs identify regular wages and negative odd IDs identify serving costs. Treat these IDs as read-only. The `source` values are `worker_estimate`, `worker_wage`, `serving_estimate`, `serving_wage` or absent for manual expenses.
- Legacy `POST /events/{id}/expenses` remains available without payer attribution. Such entries create no claim until an owner classifies them. Deleting an expense or event with protected financial history returns 409.

## Serving groups and payments

| Method and path | Input and result |
| --- | --- |
| GET /events/{id}/serving | Returns `group`, null if none. |
| POST /events/{id}/serving | Supply integer `headcount` (1–100,000) and positive decimal string `wage_per_person`. HTTP 201 returns one versioned group. |
| PUT /serving/{id} | Send both values and latest numeric `version` to correct an unconfirmed group. |
| POST /serving/{id}/confirm | Send `version` to confirm the full amount. Returns the updated group. Stale versions and subsequent changes conflict. |
| POST /serving/{id}/payments | Record a full or partial actual payment against a confirmed group. HTTP 201 returns the payment. |
| GET /serving/{id}/payments | Paged all-time group history. For recovery use only `request_id` to locate one payment. |
| GET /serving/payments | Paged history by payment date across groups. |
| GET /serving/report | Paged groups by event date. Rank events using `sort=date|headcount|wages|outstanding|rate`, descending. |

A group contains `id`, `event_id`, `version`, `headcount`, `wage_per_person`, `wage_cost`, `confirmed`, `paid_amount` and `pending_amount` (null until confirmation). The product must fit NUMERIC(12,2). Serving groups never enter individual leaderboards. History and report pages accept `page` starting at 1 and `page_size` from 1 to 100 (default 20). Across groups, use the existing Workers periods `today`, `this_week`, `last_week`, `this_month`, `last_month`, `this_year`, `last_year`, `all_time` and `custom` with both dates. These calendar presets cover the full period. The serving report returns `items`, `pagination`, `events`, `assignments`, `unconfirmed`, `confirmed`, `estimated`, `allocated`, `outstanding`, `paid_in_period`, weighted `average`, `interval` and populated `trend` buckets. Totals cover all pages.

Both group payments and `POST /event-workers/{id}/payments` accept `amount`, `payment_date`, `payment_method`, optional `payment_reference`, `request_id` and optional `payer`. Use `me` or `dad` only for actual personal funding. Omit payer for nonpersonal payments. Amounts must be positive decimal strings with up to ten integer and two fractional digits. Methods are `cash`, `upi`, `bank_transfer` or `other`. References are at most 150 characters. Dates cannot be in the future. The authenticated operator supplies the recorded identity through the session.

Use a fresh nonzero UUID per logical payment. If the outcome is uncertain, reconcile the original ID and details with history before explicitly retrying the same request. Reusing a payment ID with different details or exceeding the remaining balance returns 409. The API records transactions already made and never sends money.

## Owner ledger

All paths below require an owner. The stable codes `me` and `dad` are separate from application user IDs. Use lower-case UUIDs and the payment methods above. Owner POST requests return 201 on success.

| Path | Contract |
| --- | --- |
| POST /owners/expenses | Required `event_id`, `description`, `amount`, `expense_date`, `payer`, `payment_method` and `request_id`. Optional `payment_reference`. Returns the expense entry. |
| POST /owners/classify | Send `event_id`, `expense_id` and `payer` once for an unclassified manual expense. Unknown historical dates use the Indian creation date. |
| POST /owners/settlements | Send `payer`, `payment_date`, `payment_method`, optional `payment_reference`, `request_id` and 1–1,000 distinct `allocations`, each with a `claim_id` and positive decimal `amount`. Returns `settlement_id`. |
| POST /owners/reversals | Send `settlement_id`, `payment_date`, a nonempty `reason` of at most 255 characters and a new `request_id`. Restores every allocation of the original settlement while retaining history. |
| GET /owners/statement | Optional `payer`, `event_id`, paired `from` and `to`, `mode` and `offset`. Omit payer for combined and dates for all time. |

For expenses, settlements and reversals, retry only an identical operation under the original request ID and user. Conflicting ID reuse, cross-owner allocations, ineligible dates and over-allocation fail atomically. Personally funded payments create a claim alongside the payment. Wage confirmation creates no claim. Settlements and reversals affect only the liability ledger.

Statements contain `summary` and `page` with `total` and up to 100 `rows`. Increment `offset` by rows received. Default rows are dated movements. Filter with `mode=claims`, `history`, `events` or `pending`. Pending includes currently unsettled claims through the end date, including carried balances. Historical `closing` equals `opening + spent - received` using effective dates and signed reversals. `current` always spans all dates. `manual`, `workforce`, `total_manual`, `unclassified` and `people` separate classified personal spending, actual personally funded wages and unknown payers. Use the combined view to include unknown expenses. Allocation rows share their parent `settlement_id`. Sum signed movements once per row, never the repeated `settlement_total`.


## Income retry safety (migration 12)

`POST /events/{id}/income` accepts an optional lower-case nonzero UUID in `request_id` alongside `description` and `amount`. New mobile income forms send it. Retrying the same request as the same owner with the same event, normalized description and decimal amount returns the original entry (201). Reusing it for different data, a different owner, or a deleted entry returns 409. Concurrent same-key retries create one entry. A different key represents a new payment. Legacy callers that omit the key retain their original behavior. Migration 12 is required; its down migration refuses to drop recorded retry history.

The mobile form preserves its key and locks the entered details after an uncertain response. This is same-form retry protection, not yet a persistent income recovery queue across app restarts. Review the recorded income list before recreating an uncertain payment after leaving the form.


### Mobile recovery of uncertain financial writes

For income, personal expenses, owner settlements and settlement reversals, the
owner application saves one exact request payload to encrypted local storage
before posting it. It is scoped to the authenticated owner ID and API base URL.
On Android, the existing secure-storage flush channel is used before sending.
Restoring the app never submits a transaction. The Finance tab allows the owner
to explicitly retry the stored payload with its original UUID. Until resolved,
a different request is refused. A definitive first-attempt validation or access
rejection may clear the slot; rejection after an uncertain attempt does not.
If retry remains in conflict, an administrator must verify the existing server
record and resolve the situation before new writes. No automated bank transfer
or clearing of an unresolved request is performed. The mechanism cannot protect
against app data removal, a different device entering an unrelated UUID, or a
legacy client that does not supply request IDs.
