import { apiClient, setSessionToken } from "./client";

interface Session {
  user: { role: "owner" | "supervisor"; must_change_password: boolean };
}

function identity({ user }: Session) {
  return {
    authenticated: !user.must_change_password,
    canEdit: user.role === "owner" && !user.must_change_password,
    mustChangePassword: user.must_change_password,
  };
}

export async function login(username: string, password: string) {
  const { data } = await apiClient.post<{ data: Session & { token: string } }>(
    "/auth/login",
    { username, password },
  );
  setSessionToken(data.token);
  return identity(data);
}
export async function getSession() {
  const { data } = await apiClient.get<{ data: Session }>("/auth/session");
  return identity(data);
}
export async function changePassword(current: string, replacement: string) {
  const { data } = await apiClient.post<{ data: Session }>(
    "/auth/change-password",
    { current_password: current, new_password: replacement },
  );
  return identity(data);
}
export async function logout() {
  try {
    await apiClient.post("/auth/logout", {});
  } finally {
    setSessionToken(null);
  }
}
