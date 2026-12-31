import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import {
  cleanup,
  fireEvent,
  render,
  screen,
  within,
  waitFor,
} from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router-dom";
import { afterEach, expect, it, vi } from "vitest";
import { AuthProvider } from "../auth/AuthContext";
import { ProtectedRoute } from "../routes/ProtectedRoute";
import { login, logout, changePassword } from "../api/auth";
import { setSessionToken, apiClient } from "../api/client";
import type { CateringEvent } from "../api/events";
import { EventsPage } from "./EventsPage";

const initial: CateringEvent = {
  id: 42,
  title: "Reception",
  venue: "Hall",
  event_date: "2020-05-01",
  status: "completed",
  guest_count: 20,
  updated_at: "2026-02-01T12:00:00Z",
  created_at: "2020-03-04T00:00:00Z",
};

afterEach(() => {
  cleanup();
  setSessionToken(null);
  vi.restoreAllMocks();
});

async function setup(role = "owner") {
  let event: CateringEvent | null = { ...initial };
  const user = { role, must_change_password: false };
  const attempts: { path: string; input: unknown; tag?: string }[] = [];
  let protectedEvent = true;
  function response(data: unknown) {
    return new Response(JSON.stringify({ data }));
  }
  vi.spyOn(globalThis, "fetch").mockImplementation(async (url, options) => {
    const path = String(url).replace("/api/v1", "");
    if (path === "/auth/login") return response({ token: "fixture", user });
    const headers = new Headers(options?.headers);
    expect(headers.get("Authorization")).toBe("Bearer fixture");
    if (path === "/auth/session") return response({ user });
    if (path === "/auth/logout") return response({ authenticated: false });
    if (path === "/events")
      return response([
        ...(event ? [event] : []),
        {
          ...initial,
          id: 99,
          title: "Future",
          event_date: "2100-05-05",
          status: "upcoming",
        },
      ]);
    const input = options?.body ? JSON.parse(String(options.body)) : null;
    attempts.push({ path, input, tag: headers.get("If-Match") ?? undefined });
    if (options?.method === "DELETE") {
      if (protectedEvent)
        return new Response(
          JSON.stringify({ error: { message: "Linked worker history" } }),
          { status: 409 },
        );
      event = null;
      return new Response(null, { status: 204 });
    }
    event = { ...event, ...input };
    return response(event);
  });
  await login("example", "test");
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false } },
  });
  const invalidate = vi.spyOn(client, "invalidateQueries");
  render(
    <QueryClientProvider client={client}>
      <AuthProvider>
        <MemoryRouter>
          <Routes>
            <Route element={<ProtectedRoute />}>
              <Route path="/" element={<EventsPage />} />
            </Route>
          </Routes>
        </MemoryRouter>
      </AuthProvider>
    </QueryClientProvider>,
  );
  await screen.findByText("Reception");
  expect(screen.getByText("Future")).toBeInTheDocument();
  return {
    attempts,
    invalidate,
    allowDelete: () => {
      protectedEvent = false;
    },
  };
}
function button(name: string) {
  return screen.getAllByRole("button", { name })[0];
}
async function confirm(label: string) {
  const dialog = screen.getByRole("alertdialog");
  fireEvent.click(within(dialog).getByRole("button", { name: label }));
  await waitFor(() => expect(screen.queryByRole("alertdialog")).toBeNull());
}

it("edits past completed events in place, with zero guests and the original revision", async () => {
  const { attempts, invalidate } = await setup();
  const card = screen.getByText("Reception").closest(".event-card")!;
  fireEvent.click(within(card as HTMLElement).getByText("Edit event"));
  const dialog = within(screen.getByRole("dialog"));
  expect(dialog.getByLabelText("Event date")).toHaveValue(initial.event_date);
  fireEvent.change(dialog.getByLabelText("Guest count"), {
    target: { value: "0" },
  });
  fireEvent.change(dialog.getByLabelText("Event name"), {
    target: { value: "  New title  " },
  });
  fireEvent.click(dialog.getByText("Save changes"));
  await screen.findByText("New title");
  expect(attempts).toEqual([
    {
      path: "/events/42",
      input: {
        guest_count: 0,
        title: "New title",
        venue: "Hall",
        event_date: initial.event_date,
      },
      tag: JSON.stringify(initial.updated_at),
    },
  ]);
  for (const key of [
    ["events"],
    ["dashboard-summary"],
    ["event-financials", 42],
  ]) {
    expect(invalidate).toHaveBeenCalledWith({ queryKey: key });
  }
});

it("confirms all four transitions and refreshes the list", async () => {
  const { attempts, invalidate } = await setup();
  for (const [label, target] of [
    ["Reopen event", "running"],
    ["Move back to upcoming", "upcoming"],
    ["Start event", "running"],
    ["Complete event", "completed"],
  ]) {
    const card = screen.getByText("Reception").closest(".event-card")!;
    fireEvent.click(within(card as HTMLElement).getByText(label));
    expect(screen.getByRole("alertdialog")).toHaveTextContent("Reception");
    await confirm(label);
    expect(attempts.at(-1)).toMatchObject({
      path: "/events/42/status",
      input: { status: target },
    });
  }
  expect(invalidate).toHaveBeenCalledTimes(12);
});

it("cancels deletion, keeps protected events visible on 409, and removes an empty event", async () => {
  const { attempts, allowDelete, invalidate } = await setup();
  fireEvent.click(button("Delete event Reception"));
  const prompt = screen.getByRole("alertdialog");
  expect(prompt).toHaveTextContent("2020-05-01");
  fireEvent.click(within(prompt).getByText("Cancel"));
  expect(attempts).toHaveLength(0);
  fireEvent.click(button("Delete event Reception"));
  fireEvent.click(
    within(screen.getByRole("alertdialog")).getByText("Delete event"),
  );
  expect(await screen.findByRole("alert")).toHaveTextContent(
    "Linked worker history",
  );
  expect(screen.getByText("Reception")).toBeInTheDocument();
  allowDelete();
  await confirm("Delete event");
  expect(screen.queryByText("Reception")).toBeNull();
  expect(invalidate).toHaveBeenCalledWith({ queryKey: ["dashboard-summary"] });
});

it("hides owner actions from supervisors and clears session credentials on logout", async () => {
  await setup("supervisor");
  expect(screen.queryByText("Edit event")).toBeNull();
  expect(screen.queryByText("Reopen event")).toBeNull();
  expect(screen.queryByText("New event")).toBeNull();
  expect(screen.getAllByText("View finances")).toHaveLength(2);
  await logout();
  expect(sessionStorage.getItem("sadguru.session")).toBeNull();
});

it("requires a password change before enabling owner controls, and expires only the rejected session", async () => {
  const mock = vi
    .spyOn(globalThis, "fetch")
    .mockResolvedValueOnce(
      new Response(
        JSON.stringify({
          data: {
            token: "first",
            user: { role: "owner", must_change_password: true },
          },
        }),
      ),
    )
    .mockResolvedValueOnce(
      new Response(
        JSON.stringify({
          data: { user: { role: "owner", must_change_password: false } },
        }),
      ),
    );
  expect(await login("fixture", "initial")).toMatchObject({
    authenticated: false,
    canEdit: false,
    mustChangePassword: true,
  });
  expect(await changePassword("initial", "replacement")).toMatchObject({
    authenticated: true,
    canEdit: true,
  });
  expect(mock.mock.calls[1][0]).toBe("/api/v1/auth/change-password");
  mock.mockResolvedValueOnce(new Response(null, { status: 401 }));
  const stale = apiClient.get("/events");
  setSessionToken("next");
  await expect(stale).rejects.toMatchObject({ status: 401 });
  expect(sessionStorage.getItem("sadguru.session")).toBe("next");
  mock.mockResolvedValueOnce(new Response(null, { status: 401 }));
  await expect(apiClient.get("/events")).rejects.toMatchObject({ status: 401 });
  expect(sessionStorage.getItem("sadguru.session")).toBeNull();
});
