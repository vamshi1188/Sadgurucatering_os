import { config } from "../lib/config";

// Keep the bearer token in this tab only. Role and identity always come
// from the authenticated API response.
const sessionKey = "sadguru.session";
export function setSessionToken(token: string | null) {
  if (token) sessionStorage.setItem(sessionKey, token);
  else sessionStorage.removeItem(sessionKey);
}

export class ApiError extends Error {
  readonly status: number;

  constructor(status: number, message: string) {
    super(message);
    this.name = "ApiError";
    this.status = status;
  }
}

async function request<T>(path: string, options: RequestInit = {}): Promise<T> {
  const token =
    path === "/auth/login" ? null : sessionStorage.getItem(sessionKey);
  const response = await fetch(`${config.apiBaseUrl}${path}`, {
    ...options,
    credentials: "include",
    headers: {
      "Content-Type": "application/json",
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...options.headers,
    },
  });

  if (
    response.status === 401 &&
    token &&
    token === sessionStorage.getItem(sessionKey)
  ) {
    setSessionToken(null);
    window.dispatchEvent(new Event("sadguru:expired"));
  }

  if (!response.ok) {
    let message = `API request failed with status ${response.status}`;

    try {
      const body = await response.json();
      message = body?.error?.message ?? message;
    } catch {
      // Keep the default message.
    }

    throw new ApiError(response.status, message);
  }

  if (response.status === 204) {
    return undefined as T;
  }

  return (await response.json()) as T;
}

export const apiClient = {
  get<T>(path: string) {
    return request<T>(path);
  },

  post<T>(path: string, body: unknown) {
    return request<T>(path, {
      method: "POST",
      body: JSON.stringify(body),
    });
  },

  patch<T>(path: string, body: unknown, ifMatch?: string) {
    return request<T>(path, {
      method: "PATCH",
      headers: ifMatch ? { "If-Match": JSON.stringify(ifMatch) } : {},
      body: JSON.stringify(body),
    });
  },

  delete<T = void>(path: string) {
    return request<T>(path, { method: "DELETE" });
  },
};
