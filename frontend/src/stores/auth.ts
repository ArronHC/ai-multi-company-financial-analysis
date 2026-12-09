import { defineStore } from 'pinia';
import http, { unwrap } from '@/api/http';

export interface UserProfile {
  user_id: number;
  username: string;
  real_name: string;
  email?: string;
  role_code: 'analyst' | 'cfo' | 'ir' | 'auditor' | 'admin';
  role_name: string;
  dept_id?: number;
  dept_name?: string;
  permissions: Record<string, boolean>;
  company_ids: number[];
}

interface AuthState {
  token: string | null;
  user: UserProfile | null;
}

const TOKEN_KEY = 'ai_fas_token';
const USER_KEY = 'ai_fas_user';

function readStoredUser(): UserProfile | null {
  try {
    const raw = sessionStorage.getItem(USER_KEY);
    return raw ? (JSON.parse(raw) as UserProfile) : null;
  } catch {
    return null;
  }
}

export const useAuthStore = defineStore('auth', {
  state: (): AuthState => ({
    token: sessionStorage.getItem(TOKEN_KEY),
    user: readStoredUser(),
  }),
  getters: {
    isLoggedIn: (state) => Boolean(state.token && state.user),
    roleCode: (state) => state.user?.role_code || '',
    roleName: (state) => state.user?.role_name || '未登录访客',
  },
  actions: {
    setSession(token: string, user: UserProfile) {
      this.token = token;
      this.user = user;
      sessionStorage.setItem(TOKEN_KEY, token);
      sessionStorage.setItem(USER_KEY, JSON.stringify(user));
    },
    clearSession() {
      this.token = null;
      this.user = null;
      sessionStorage.removeItem(TOKEN_KEY);
      sessionStorage.removeItem(USER_KEY);
    },
    async fetchMe() {
      if (!this.token) return null;
      try {
        const user = await unwrap<UserProfile>(http.get('/auth/me'));
        this.user = user;
        sessionStorage.setItem(USER_KEY, JSON.stringify(user));
        return user;
      } catch {
        this.clearSession();
        return null;
      }
    },
    async logout() {
      try {
        if (this.token) {
          await http.post('/auth/logout');
        }
      } catch {
        // Ignore network errors during logout cleanup
      } finally {
        this.clearSession();
      }
    },
    hasRole(...roles: string[]) {
      if (!this.user) return false;
      if (roles.length === 0) return true;
      return roles.includes(this.user.role_code);
    },
  },
});
