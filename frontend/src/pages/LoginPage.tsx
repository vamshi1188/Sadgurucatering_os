import { useState } from "react";
import type { FormEvent } from "react";
import { useNavigate } from "react-router-dom";
import { ApiError } from "../api/client";
import { Button } from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import { Input } from "../components/ui/Input";
import { useAuth } from "../auth/useAuth";

export function LoginPage() {
  const navigate = useNavigate();
  const { login, mustChangePassword, changePassword, logout, loading } =
    useAuth();

  const [username, setUsername] = useState("");
  const [replacement, setReplacement] = useState("");
  const [password, setPassword] = useState("");
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState("");

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();

    setError("");
    setSubmitting(true);

    try {
      if (mustChangePassword) await changePassword(password, replacement);
      else await login(username.trim(), password);
      setPassword("");
      setReplacement("");
      navigate("/", { replace: true });
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        setError("Invalid username or password.");
      } else {
        setError(
          err instanceof ApiError
            ? err.message
            : "Unable to sign in. Please try again.",
        );
      }
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <main className="login-page">
      <Card>
        <div className="login-content">
          <h1>Sadguru Catering OS</h1>
          <p>
            {mustChangePassword
              ? "Change your password to continue."
              : "Sign in to continue."}
          </p>

          <form onSubmit={handleSubmit}>
            {!mustChangePassword && (
              <>
                <label htmlFor="username">Username</label>
                <Input
                  id="username"
                  value={username}
                  onChange={(e) => setUsername(e.target.value)}
                  autoComplete="username"
                  disabled={submitting}
                  required
                />
              </>
            )}
            <label htmlFor="password">
              {mustChangePassword ? "Current password" : "Password"}
            </label>

            <Input
              id="password"
              name="password"
              type="password"
              value={password}
              onChange={(event) => setPassword(event.target.value)}
              autoComplete="current-password"
              required
              disabled={submitting}
            />

            {mustChangePassword && (
              <>
                <label htmlFor="replacement">New password</label>
                <Input
                  id="replacement"
                  type="password"
                  autoComplete="new-password"
                  value={replacement}
                  onChange={(e) => setReplacement(e.target.value)}
                  required
                  disabled={submitting}
                />
                <Button
                  variant="secondary"
                  type="button"
                  onClick={() => void logout()}
                  disabled={submitting}
                >
                  Sign out
                </Button>
              </>
            )}
            {error && (
              <p role="alert" className="login-error">
                {error}
              </p>
            )}

            <Button
              type="submit"
              disabled={loading || submitting || password.length === 0}
            >
              {submitting
                ? "Please wait…"
                : mustChangePassword
                  ? "Change password"
                  : "Sign in"}
            </Button>
          </form>
        </div>
      </Card>
    </main>
  );
}
