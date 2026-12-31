import { createContext } from "react";

export interface AuthContextValue {
  authenticated: boolean;
  loading: boolean;
  canEdit: boolean;
  mustChangePassword: boolean;
  changePassword: (current: string, replacement: string) => Promise<void>;
  login: (username: string, password: string) => Promise<void>;
  logout: () => Promise<void>;
}

export const AuthContext = createContext<AuthContextValue | null>(null);
