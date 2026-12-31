import { apiClient } from "./client";

export type EventStatus = "upcoming" | "running" | "completed";

export interface CateringEvent {
  id: number;
  title: string;
  event_date: string;
  venue: string;
  guest_count: number;
  status: EventStatus;
  created_at: string;
  updated_at: string;
}

export interface CreateEventInput {
  title: string;
  event_date: string;
  venue: string;
  guest_count: number;
}

interface ApiResponse<T> {
  data: T;
  meta?: Record<string, unknown>;
}

export function getEvents() {
  return apiClient.get<ApiResponse<CateringEvent[]>>("/events");
}

export function createEvent(input: CreateEventInput) {
  return apiClient.post<ApiResponse<CateringEvent>>("/events", input);
}

export function updateEvent(
  id: number,
  input: Partial<CreateEventInput>,
  updatedAt?: string,
) {
  return apiClient.patch<ApiResponse<CateringEvent>>(
    `/events/${id}`,
    input,
    updatedAt,
  );
}

export function updateEventStatus(id: number, status: EventStatus) {
  return apiClient.patch<ApiResponse<CateringEvent>>(`/events/${id}/status`, {
    status,
  });
}

export function deleteEvent(id: number) {
  return apiClient.delete(`/events/${id}`);
}
