import axios, { AxiosError } from 'axios';
import { ElMessage } from 'element-plus';

export interface ApiResponse<T = unknown> {
  code: number;
  message: string;
  data: T;
}

export interface PageResult<T = unknown> {
  items: T[];
  total: number;
  page: number;
  page_size: number;
}

const http = axios.create({
  baseURL: '/api/v1',
  timeout: 15000,
  headers: {
    'Content-Type': 'application/json',
  },
});

http.interceptors.request.use((config) => {
  const token = sessionStorage.getItem('ai_fas_token');
  if (token) {
    config.headers.Authorization = `Bearer ${token}`;
  }
  return config;
});

http.interceptors.response.use(
  (res) => {
    const payload = res.data as ApiResponse;
    if (payload && typeof payload.code === 'number' && payload.code !== 200) {
      ElMessage.error(payload.message || '请求处理失败');
      return Promise.reject(new Error(payload.message || '业务异常'));
    }
    return res;
  },
  (err: AxiosError<ApiResponse>) => {
    const status = err.response?.status;
    const msg = err.response?.data?.message || err.message || '网络异常，请稍后重试';
    if (status === 401) {
      sessionStorage.removeItem('ai_fas_token');
      sessionStorage.removeItem('ai_fas_user');
      ElMessage.warning(msg || '登录状态已失效，请重新登录');
      if (!window.location.hash.includes('/p-02')) {
        window.location.hash = '#/p-02';
      }
    } else if (status === 403) {
      ElMessage.error(`权限不足（403）：${msg}`);
    } else if (status === 409) {
      ElMessage.warning(`版本或资源冲突（409）：${msg}`);
    } else if (status === 429) {
      ElMessage.error(msg || '失败次数过多，账号已临时锁定');
    } else if (status === 422 || status === 400) {
      ElMessage.warning(msg);
    } else {
      ElMessage.error(msg);
    }
    return Promise.reject(err);
  }
);

export async function unwrap<T>(promise: Promise<{ data: ApiResponse<T> }>): Promise<T> {
  const res = await promise;
  return res.data.data;
}

export default http;
