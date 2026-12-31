import { useEffect, useMemo, useState, type ReactNode } from "react";
import { useQueryClient } from "@tanstack/react-query";
import * as auth from "../api/auth";
import { AuthContext, type AuthContextValue } from "./auth-context";

const signedOut = {
  authenticated: false,
  canEdit: false,
  mustChangePassword: false,
};

export function AuthProvider({ children }: { children: ReactNode }) {
  const [identity, setIdentity] = useState(signedOut);
  const [loading, setLoading] = useState(true);
  const client = useQueryClient();
  useEffect(() => {
    let mounted = true;
    function expired() {
      client.clear();
      setIdentity(signedOut);
    }
    window.addEventListener("sadguru:expired", expired);
    auth
      .getSession()
      .then((result) => {
        if (mounted) setIdentity(result);
      })
      .catch(() => {
        if (mounted) setIdentity(signedOut);
      })
      .finally(() => {
        if (mounted) setLoading(false);
      });
    return () => {
      mounted = false;
      window.removeEventListener("sadguru:expired", expired);
    };
  }, [client]);

  const value = useMemo<AuthContextValue>(
    () => ({
      ...identity,
      loading,
      async login(username, password) {
        const next = await auth.login(username, password);
        client.clear();
        setIdentity(next);
      },
      async changePassword(current, replacement) {
        setIdentity(await auth.changePassword(current, replacement));
      },
      async logout() {
        try {
          await auth.logout();
        } finally {
          client.clear();
          setIdentity(signedOut);
        }
      },
    }),
    [identity, loading, client],
  );
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}
