import axios from 'axios';

const baseURL =
  (import.meta.env.VITE_API_BASE_URL as string | undefined) ??
  (import.meta.env.PROD ? '/api/v1' : 'http://localhost:3000/api/v1');
export const api = axios.create({
  baseURL,
  withCredentials: true,
  headers: { 'Content-Type': 'application/json' },
});

api.interceptors.request.use((config) => {
  const token = localStorage.getItem('token');
  if (token) config.headers.Authorization = `Bearer ${token}`;
  return config;
});

api.interceptors.response.use(
  (response) => response,
  (error: unknown) => {
    if (axios.isAxiosError(error) && error.response?.status === 401) {
      const data = error.response.data as { message?: string; errors?: { code?: string } } | undefined;
      if (data?.errors?.code === 'ERR-AUTH-04' && data.message) {
        sessionStorage.setItem('auth_notice', data.message);
      }
      localStorage.removeItem('token');
      localStorage.removeItem('user');
      if (!window.location.hash.startsWith('#/login') && !window.location.hash.startsWith('#/lupa-password')) {
      window.location.hash = '#/login';
      // Reload penuh agar state auth di memori (AuthContext) ikut ter-reset.
      window.location.reload();
    }
    }
    return Promise.reject(error);
  },
);
