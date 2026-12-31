import { useAuth } from "../auth/useAuth";
import { useMemo, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useSearchParams } from "react-router-dom";
import {
  createEvent,
  deleteEvent,
  getEvents,
  updateEvent,
  updateEventStatus,
  type CreateEventInput,
  type CateringEvent,
  type EventStatus,
} from "../api/events";
import {
  addEventExpense,
  addEventIncome,
  deleteEventExpense,
  getEventFinancials,
  type EventFinancials,
} from "../api/finance";
import { groupEventsByDate } from "./groupEventsByDate";
import { Badge } from "../components/ui/Badge";
import { Button } from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import { Input } from "../components/ui/Input";

type Filter = "all" | EventStatus;
type FinanceEntryType = "income" | "expense";

function localDateKey(date = new Date()) {
  return new Intl.DateTimeFormat("sv-SE", { timeZone: "Asia/Kolkata" }).format(
    date,
  );
}

function formatDate(value: string) {
  const date = new Date(value.slice(0, 10) + "T00:00:00Z");
  return {
    month: date
      .toLocaleDateString("en-IN", { month: "short", timeZone: "UTC" })
      .toUpperCase(),
    day: date.toLocaleDateString("en-IN", { day: "2-digit", timeZone: "UTC" }),
  };
}

function formatCurrency(value: string) {
  const amount = Number(value);

  if (!Number.isFinite(amount)) {
    return "—";
  }

  return new Intl.NumberFormat("en-IN", {
    style: "currency",
    currency: "INR",
    maximumFractionDigits: 2,
  }).format(amount);
}

function FinancePanel({
  event,
  financials,
  loading,
  error,
  entryType,
  onEntryTypeChange,
  onSubmit,
  onDeleteExpense,
  pending,
  mutationError,
  deletingExpenseId,
}: {
  event: CateringEvent;
  financials?: EventFinancials;
  loading: boolean;
  error: boolean;
  entryType: FinanceEntryType | null;
  onEntryTypeChange: (type: FinanceEntryType | null) => void;
  onSubmit: (
    type: FinanceEntryType,
    description: string,
    amount: string,
  ) => void;
  pending: boolean;
  mutationError: unknown;
  onDeleteExpense: (entryId: number) => void;
  deletingExpenseId: number | null;
}) {
  const { canEdit } = useAuth();
  const [description, setDescription] = useState("");
  const [amount, setAmount] = useState("");

  function submitEntry(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();

    if (!entryType) {
      return;
    }

    onSubmit(entryType, description.trim(), amount);
    setDescription("");
    setAmount("");
  }

  return (
    <div className="finance-panel">
      <div className="finance-header">
        <div>
          <span className="section-kicker">EVENT FINANCE</span>
          <h4>{event.title}</h4>
        </div>
      </div>

      {loading && (
        <div className="finance-state">
          <span className="loading-pulse" />
          <span>Loading financials...</span>
        </div>
      )}

      {error && (
        <div className="finance-state finance-error">
          <strong>Unable to load financials.</strong>
          <span>Check that the backend is running and try again.</span>
        </div>
      )}

      {!loading && !error && financials && (
        <>
          <div className="finance-summary">
            <div className="finance-summary-card">
              <span>Total income</span>
              <strong>{formatCurrency(financials.total_income)}</strong>
            </div>

            <div className="finance-summary-card">
              <span>Total expenses</span>
              <strong>{formatCurrency(financials.total_expenses)}</strong>
            </div>

            <div className="finance-summary-card finance-profit">
              <span>Profit</span>
              <strong>{formatCurrency(financials.profit)}</strong>
            </div>
          </div>

          <div className="finance-columns">
            <div className="finance-entry-section">
              <div className="finance-section-heading">
                <h5>Income</h5>
                {canEdit && (
                  <button
                    className="finance-add-link"
                    type="button"
                    onClick={() => onEntryTypeChange("income")}
                  >
                    + Add income
                  </button>
                )}
              </div>

              {financials.income.length === 0 ? (
                <p className="finance-empty">No income entries yet.</p>
              ) : (
                <div className="finance-entry-list">
                  {financials.income.map((entry) => (
                    <div className="finance-entry" key={entry.id}>
                      <span>{entry.description}</span>
                      <strong>{formatCurrency(entry.amount)}</strong>
                    </div>
                  ))}
                </div>
              )}
            </div>

            <div className="finance-entry-section">
              <div className="finance-section-heading">
                <h5>Expenses</h5>
                {canEdit && (
                  <button
                    className="finance-add-link"
                    type="button"
                    onClick={() => onEntryTypeChange("expense")}
                  >
                    + Add expense
                  </button>
                )}
              </div>

              {financials.expenses.length === 0 ? (
                <p className="finance-empty">No expense entries yet.</p>
              ) : (
                <div className="finance-entry-list">
                  {financials.expenses.map((entry) => (
                    <div className="finance-entry" key={entry.id}>
                      <span>
                        {entry.source === "worker_estimate" &&
                          "Estimated wage · "}
                        {entry.source === "worker_wage" && "Worker wage · "}
                        {entry.description}
                      </span>
                      <div className="finance-entry-value">
                        <strong>{formatCurrency(entry.amount)}</strong>
                        {canEdit && !entry.source && entry.id > 0 && (
                          <Button
                            className="finance-delete-button"
                            variant="danger"
                            type="button"
                            aria-label={`Delete expense ${entry.description}`}
                            onClick={() => onDeleteExpense(entry.id)}
                            disabled={deletingExpenseId === entry.id}
                          >
                            {deletingExpenseId === entry.id ? "..." : "×"}
                          </Button>
                        )}
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </div>

          {canEdit && entryType && (
            <form className="finance-form" onSubmit={submitEntry}>
              <div className="finance-form-heading">
                <strong>
                  Add {entryType === "income" ? "income" : "expense"}
                </strong>
                <button
                  type="button"
                  className="finance-form-close"
                  onClick={() => onEntryTypeChange(null)}
                  aria-label="Close finance form"
                >
                  ×
                </button>
              </div>

              <label>
                Description
                <Input
                  value={description}
                  onChange={(e) => setDescription(e.target.value)}
                  placeholder={
                    entryType === "income"
                      ? "Catering advance"
                      : "Food supplies"
                  }
                  required
                />
              </label>

              <label>
                Amount
                <Input
                  type="number"
                  min="0.01"
                  step="0.01"
                  value={amount}
                  onChange={(e) => setAmount(e.target.value)}
                  placeholder="50000.00"
                  required
                />
              </label>

              {mutationError !== null && mutationError !== undefined && (
                <p className="form-error">
                  {mutationError instanceof Error
                    ? mutationError.message
                    : "Unable to save financial entry"}
                </p>
              )}

              <div className="finance-form-actions">
                <Button
                  variant="secondary"
                  type="button"
                  onClick={() => onEntryTypeChange(null)}
                >
                  Cancel
                </Button>
                <Button disabled={pending}>
                  {pending ? "Saving..." : "Save entry"}
                </Button>
              </div>
            </form>
          )}
        </>
      )}
    </div>
  );
}

function EventCard({
  event,
  onAction,
  onEdit,
  pending,
  expanded,
  onToggleFinance,
}: {
  event: CateringEvent;
  onAction: (action: Action) => void;
  onEdit: (event: CateringEvent) => void;
  pending: boolean;
  expanded: boolean;
  onToggleFinance: (event: CateringEvent) => void;
}) {
  const { canEdit } = useAuth();
  const date = formatDate(event.event_date);

  const financialsQuery = useQuery({
    queryKey: ["event-financials", event.id],
    queryFn: () => getEventFinancials(event.id),
    enabled: expanded,
  });

  const queryClient = useQueryClient();
  const [entryType, setEntryType] = useState<FinanceEntryType | null>(null);
  const [deletingExpenseId, setDeletingExpenseId] = useState<number | null>(
    null,
  );

  const incomeMutation = useMutation({
    mutationFn: ({
      description,
      amount,
    }: {
      description: string;
      amount: string;
    }) => addEventIncome(event.id, { description, amount }),
    onSuccess: () => {
      void queryClient.invalidateQueries({
        queryKey: ["event-financials", event.id],
      });
      void queryClient.invalidateQueries({
        queryKey: ["dashboard-summary"],
      });
      setEntryType(null);
    },
  });

  const expenseMutation = useMutation({
    mutationFn: ({
      description,
      amount,
    }: {
      description: string;
      amount: string;
    }) => addEventExpense(event.id, { description, amount }),
    onSuccess: () => {
      void queryClient.invalidateQueries({
        queryKey: ["event-financials", event.id],
      });
      void queryClient.invalidateQueries({
        queryKey: ["dashboard-summary"],
      });
      setEntryType(null);
    },
  });

  const deleteExpenseMutation = useMutation({
    mutationFn: (entryId: number) => deleteEventExpense(event.id, entryId),
    onSuccess: () => {
      void queryClient.invalidateQueries({
        queryKey: ["event-financials", event.id],
      });
      void queryClient.invalidateQueries({
        queryKey: ["dashboard-summary"],
      });
      setDeletingExpenseId(null);
    },
    onError: () => setDeletingExpenseId(null),
  });

  function deleteExpense(entryId: number) {
    if (!window.confirm("Delete this expense?")) {
      return;
    }

    setDeletingExpenseId(entryId);
    deleteExpenseMutation.mutate(entryId);
  }

  function submitFinanceEntry(
    type: FinanceEntryType,
    description: string,
    amount: string,
  ) {
    if (type === "income") {
      incomeMutation.mutate({ description, amount });
    } else {
      expenseMutation.mutate({ description, amount });
    }
  }

  const financePending = incomeMutation.isPending || expenseMutation.isPending;

  const financeError = incomeMutation.error ?? expenseMutation.error;

  return (
    <Card className="event-card">
      <div className="event-card-date">
        <span>{date.month}</span>
        <strong>{date.day}</strong>
      </div>

      <div className="event-card-body">
        <div className="event-card-heading">
          <div>
            <h3>{event.title}</h3>
            <p>{event.venue}</p>
          </div>
          <Badge tone={event.status}>{event.status}</Badge>
        </div>

        <div className="event-card-footer">
          <span className="guest-count">
            <strong>{event.guest_count.toLocaleString("en-IN")}</strong> guests
          </span>

          <div className="event-actions">
            <Button
              variant="secondary"
              onClick={() => onToggleFinance(event)}
              aria-expanded={expanded}
            >
              {expanded ? "Hide finances" : "View finances"}
            </Button>

            {canEdit && (
              <>
                <Button
                  variant="secondary"
                  disabled={pending}
                  onClick={() => onEdit(event)}
                >
                  Edit event
                </Button>
                {transitions[event.status].map(([target, label]) => (
                  <Button
                    key={target}
                    variant={
                      event.status === "upcoming" ? "primary" : "secondary"
                    }
                    disabled={pending}
                    onClick={() => onAction({ event, target, label })}
                  >
                    {label}
                  </Button>
                ))}
                <Button
                  className="event-delete-button"
                  variant="danger"
                  onClick={() =>
                    onAction({ event, target: "delete", label: "Delete event" })
                  }
                  disabled={pending}
                  aria-label={`Delete event ${event.title}`}
                >
                  Delete
                </Button>
              </>
            )}
          </div>
        </div>

        {expanded && (
          <FinancePanel
            event={event}
            financials={financialsQuery.data?.data}
            loading={financialsQuery.isLoading}
            error={financialsQuery.isError}
            entryType={entryType}
            onEntryTypeChange={setEntryType}
            onSubmit={submitFinanceEntry}
            onDeleteExpense={deleteExpense}
            pending={financePending}
            mutationError={financeError}
            deletingExpenseId={deletingExpenseId}
          />
        )}
      </div>
    </Card>
  );
}

const transitions: Record<EventStatus, [EventStatus, string][]> = {
  upcoming: [["running", "Start event"]],
  running: [
    ["completed", "Complete event"],
    ["upcoming", "Move back to upcoming"],
  ],
  completed: [["running", "Reopen event"]],
};
type Action = {
  event: CateringEvent;
  target: EventStatus | "delete";
  label: string;
};

function EventForm({
  event,
  pending,
  error,
  close,
  save,
}: {
  event: CateringEvent | null;
  pending: boolean;
  error: Error | null;
  close: () => void;
  save: (input: CreateEventInput) => void;
}) {
  const [title, setTitle] = useState(event?.title ?? "");
  const [venue, setVenue] = useState(event?.venue ?? "");
  const [date, setDate] = useState(event?.event_date.slice(0, 10) ?? "");
  const [guests, setGuests] = useState(event?.guest_count.toString() ?? "");
  const [invalid, setInvalid] = useState("");
  const label = event ? "Edit event" : "Create event";
  function submit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    if (pending) return;
    const input = {
      title: title.trim(),
      venue: venue.trim(),
      event_date: date,
      guest_count: Number(guests),
    };
    if (
      !input.title ||
      !input.venue ||
      [input.title, input.venue].some((value) => Array.from(value).length > 255)
    ) {
      setInvalid("Use 1–255 characters each for the event name and venue.");
      return;
    }
    setInvalid("");
    save(input);
  }
  return (
    <div
      className="modal-backdrop"
      onMouseDown={(e) => {
        if (!pending && e.target === e.currentTarget) close();
      }}
    >
      <section
        className="modal"
        role="dialog"
        aria-modal="true"
        aria-labelledby="event-form-title"
      >
        <div className="modal-header">
          <h2 id="event-form-title">{label}</h2>
          <button
            type="button"
            className="modal-close"
            onClick={close}
            aria-label="Close"
            disabled={pending}
          >
            ×
          </button>
        </div>
        <form onSubmit={submit}>
          <label>
            Event name
            <Input
              autoFocus
              required
              value={title}
              disabled={pending}
              onChange={(e) => setTitle(e.target.value)}
              placeholder="Wedding Reception"
            />
          </label>
          <label>
            Event date
            <Input
              type="date"
              min="1900-01-01"
              max="2100-12-31"
              required
              value={date}
              disabled={pending}
              onChange={(e) => setDate(e.target.value)}
            />
          </label>
          <label>
            Venue
            <Input
              required
              value={venue}
              disabled={pending}
              onChange={(e) => setVenue(e.target.value)}
              placeholder="Sadguru Function Hall"
            />
          </label>
          <label>
            Guest count
            <Input
              type="number"
              min="0"
              max="2147483647"
              step="1"
              required
              value={guests}
              disabled={pending}
              onChange={(e) => setGuests(e.target.value)}
              placeholder="500"
            />
          </label>
          {(invalid || error) && (
            <p role="alert" className="form-error">
              {invalid || error?.message}
            </p>
          )}
          <div className="modal-actions">
            <Button
              variant="secondary"
              type="button"
              onClick={close}
              disabled={pending}
            >
              Cancel
            </Button>
            <Button disabled={pending}>
              {pending ? "Saving…" : event ? "Save changes" : label}
            </Button>
          </div>
        </form>
      </section>
    </div>
  );
}

export function EventsPage() {
  const { canEdit } = useAuth();
  const [searchParams] = useSearchParams();
  const client = useQueryClient();
  const [filter, setFilter] = useState<Filter>("all");
  const [form, setForm] = useState<CateringEvent | null | undefined>(undefined);
  const [action, setAction] = useState<Action | null>(null);
  const [expanded, setExpanded] = useState<number | null>(
    () => Number(searchParams.get("event")) || null,
  );
  const query = useQuery({ queryKey: ["events"], queryFn: getEvents });
  async function refresh(id: number) {
    await Promise.all([
      client.invalidateQueries({ queryKey: ["events"] }),
      client.invalidateQueries({ queryKey: ["dashboard-summary"] }),
      client.invalidateQueries({ queryKey: ["event-financials", id] }),
    ]);
  }
  const save = useMutation({
    mutationFn: (input: CreateEventInput) =>
      form ? updateEvent(form.id, input, form.updated_at) : createEvent(input),
    onSuccess: async ({ data }) => {
      await refresh(data.id);
      setForm(undefined);
    },
  });
  const manage = useMutation({
    mutationFn: async ({ event, target }: Action) => {
      if (target === "delete") await deleteEvent(event.id);
      else await updateEventStatus(event.id, target);
    },
    onSuccess: async (_, { event, target }) => {
      if (target === "delete") {
        if (expanded === event.id) setExpanded(null);
        client.removeQueries({ queryKey: ["event-financials", event.id] });
      }
      await refresh(event.id);
      setAction(null);
    },
  });
  const events = useMemo(() => query.data?.data ?? [], [query.data]);
  const filtered = useMemo(
    () =>
      filter === "all" ? events : events.filter((e) => e.status === filter),
    [events, filter],
  );
  const groups = useMemo(() => groupEventsByDate(filtered), [filtered]);
  const today = localDateKey();
  const dates = Object.keys(groups).sort();
  const sections = [
    ["TODAY", dates.filter((d) => d === today)],
    ["UPCOMING", dates.filter((d) => d > today)],
    ["PAST EVENTS", dates.filter((d) => d < today).reverse()],
  ] as const;
  function openForm(event: CateringEvent | null) {
    save.reset();
    setForm(event);
  }
  return (
    <div className="events-page">
      <section className="page-heading">
        <div>
          <span className="section-kicker">EVENT MANAGEMENT</span>
          <h1>Events</h1>
          <p>Plan, track and complete your catering operations.</p>
        </div>
        {canEdit && (
          <Button onClick={() => openForm(null)}>
            <span className="button-plus">+</span>New event
          </Button>
        )}
      </section>
      <section className="stats-grid" aria-label="Event statistics">
        {(["upcoming", "running", "completed"] as const).map((key, i) => (
          <Card key={key} className={`stat-card stat-${key}`}>
            <span>{key.toUpperCase()}</span>
            <strong>{events.filter((e) => e.status === key).length}</strong>
            <small>
              {["Scheduled events", "Currently active", "Finished events"][i]}
            </small>
          </Card>
        ))}
      </section>
      <section className="events-toolbar">
        <div className="filter-tabs" role="group" aria-label="Event filters">
          {(["all", "upcoming", "running", "completed"] as Filter[]).map(
            (item) => (
              <button
                key={item}
                aria-pressed={filter === item}
                className={filter === item ? "filter-active" : ""}
                onClick={() => setFilter(item)}
              >
                {item === "all" ? "All events" : item}
              </button>
            ),
          )}
        </div>
        <span className="event-total">{filtered.length} events</span>
      </section>
      {query.isLoading && (
        <div className="state-panel">
          <div className="loading-pulse" />
          <p>Loading events...</p>
        </div>
      )}
      {query.isError && (
        <div role="alert" className="state-panel state-error">
          <strong>Unable to load events</strong>
          <p>{query.error.message}</p>
          <Button variant="secondary" onClick={() => void query.refetch()}>
            Try again
          </Button>
        </div>
      )}
      {query.isSuccess && !filtered.length && (
        <div className="state-panel">
          <strong>
            {filter === "all" ? "No events" : `No ${filter} events`}
          </strong>
          {canEdit && (
            <Button onClick={() => openForm(null)}>Create event</Button>
          )}
        </div>
      )}
      <div className="event-day-groups">
        {sections.map(
          ([heading, keys]) =>
            keys.length > 0 && (
              <section key={heading} className="event-day-group">
                <div className="event-day-heading">
                  <span className="section-kicker">{heading}</span>
                  <strong>
                    {keys.reduce((n, k) => n + groups[k].length, 0)} events
                  </strong>
                </div>
                {keys.map((date) => (
                  <div className="event-status-group" key={date}>
                    <h3>
                      {new Date(
                        date.slice(0, 10) + "T00:00:00Z",
                      ).toLocaleDateString("en-IN", {
                        dateStyle: "medium",
                        timeZone: "UTC",
                      })}
                    </h3>
                    {groups[date].map((event) => (
                      <EventCard
                        key={event.id}
                        event={event}
                        pending={manage.isPending || save.isPending}
                        onEdit={openForm}
                        onAction={(a) => {
                          manage.reset();
                          setAction(a);
                        }}
                        expanded={expanded === event.id}
                        onToggleFinance={(e) =>
                          setExpanded((id) => (id === e.id ? null : e.id))
                        }
                      />
                    ))}
                  </div>
                ))}
              </section>
            ),
        )}
      </div>
      {canEdit && form !== undefined && (
        <EventForm
          event={form}
          pending={save.isPending}
          error={save.error}
          close={() => setForm(undefined)}
          save={save.mutate}
        />
      )}
      {canEdit && action && (
        <div className="modal-backdrop">
          <section
            role="alertdialog"
            aria-modal="true"
            aria-labelledby="confirm-event"
            className="modal"
          >
            <h2 id="confirm-event">{action.label}?</h2>
            <p>
              “{action.event.title}” · {action.event.event_date.slice(0, 10)}
            </p>
            <p>
              {action.target === "delete"
                ? "This permanently deletes the event and cannot be undone. Events with financial records or worker history are protected."
                : `This event will move to ${action.target}. Financial records, assignments and payments will be preserved.`}
            </p>
            {manage.error && (
              <p role="alert" className="form-error">
                {manage.error.message}
              </p>
            )}
            <div className="modal-actions">
              <Button
                autoFocus
                variant="secondary"
                disabled={manage.isPending}
                onClick={() => setAction(null)}
              >
                Cancel
              </Button>
              <Button
                variant={action.target === "delete" ? "danger" : "primary"}
                disabled={manage.isPending}
                onClick={() => manage.mutate(action)}
              >
                {manage.isPending ? "Saving…" : action.label}
              </Button>
            </div>
          </section>
        </div>
      )}
    </div>
  );
}
