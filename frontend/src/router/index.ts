import { createRouter, createWebHashHistory, type RouteRecordRaw } from 'vue-router';
import { useAuthStore } from '@/stores/auth';
import { ElMessage } from 'element-plus';

export interface PageMeta {
  pageId: string;
  title: string;
  group: string;
  icon: string;
  public?: boolean;
  hideInNav?: boolean;
  standalone?: boolean;
  roles?: string[];
  fr: string;
}

export const NAV_GROUP_ORDER = ['总览与决策', '财务核心分析', 'AI 智能体与数据', '系统治理与消息'];

export const PAGE_ROUTES: Array<{ path: string; name: string; meta: PageMeta; component: () => Promise<unknown> }> = [
  // 1. 总览与决策
  {
    path: '/p-01',
    name: 'P01',
    meta: { pageId: 'P-01', title: '多公司总览门户', group: '总览与决策', icon: 'House', public: true, fr: 'FR-M10-01/02' },
    component: () => import('@/views/P01PortalView.vue'),
  },
  {
    path: '/p-14',
    name: 'P14',
    meta: { pageId: 'P-14', title: '财务总览驾驶舱', group: '总览与决策', icon: 'Odometer', fr: 'FR-M10-01' },
    component: () => import('@/views/P14DashboardView.vue'),
  },

  // 独立认证页（不占据左侧主菜单）
  {
    path: '/p-02',
    name: 'P02',
    meta: { pageId: 'P-02', title: '登录与注册', group: '认证', icon: 'User', public: true, hideInNav: true, standalone: true, fr: 'FR-M1-01' },
    component: () => import('@/views/P02AuthView.vue'),
  },

  // 2. 财务核心分析
  {
    path: '/p-08',
    name: 'P08',
    meta: { pageId: 'P-08', title: '报表解析与口径', group: '财务核心分析', icon: 'Document', roles: ['analyst', 'cfo', 'auditor', 'ir', 'admin'], fr: 'FR-M4-01~05' },
    component: () => import('@/views/P08StatementView.vue'),
  },
  {
    path: '/p-09',
    name: 'P09',
    meta: { pageId: 'P-09', title: '多公司指标对比', group: '财务核心分析', icon: 'TrendCharts', fr: 'FR-M5-01~05' },
    component: () => import('@/views/P09IndicatorView.vue'),
  },
  {
    path: '/p-10',
    name: 'P10',
    meta: { pageId: 'P-10', title: '跨公司风险预警', group: '财务核心分析', icon: 'Warning', roles: ['cfo', 'analyst', 'auditor', 'admin'], fr: 'FR-M6-01~05' },
    component: () => import('@/views/P10RiskAlertView.vue'),
  },
  {
    path: '/p-12',
    name: 'P12',
    meta: { pageId: 'P-12', title: '深度对标与披露', group: '财务核心分析', icon: 'DataAnalysis', roles: ['ir', 'cfo', 'analyst', 'auditor'], fr: 'FR-M8-01~05' },
    component: () => import('@/views/P12BenchmarkView.vue'),
  },
  {
    path: '/p-13',
    name: 'P13',
    meta: { pageId: 'P-13', title: '智能报告中心', group: '财务核心分析', icon: 'Notebook', fr: 'FR-M9-01~05' },
    component: () => import('@/views/P13ReportView.vue'),
  },

  // 3. AI 智能体与数据
  {
    path: '/p-11',
    name: 'P11',
    meta: { pageId: 'P-11', title: '多公司智能问答', group: 'AI 智能体与数据', icon: 'ChatDotRound', fr: 'FR-M7-01~05' },
    component: () => import('@/views/P11QaChatView.vue'),
  },
  {
    path: '/p-07',
    name: 'P07',
    meta: { pageId: 'P-07', title: '工作流编排监控', group: 'AI 智能体与数据', icon: 'Share', roles: ['analyst', 'admin', 'cfo', 'auditor'], fr: 'FR-M3-02/04, FR-M7-01' },
    component: () => import('@/views/P07WorkflowView.vue'),
  },
  {
    path: '/p-06',
    name: 'P06',
    meta: { pageId: 'P-06', title: '智能体与模型', group: 'AI 智能体与数据', icon: 'Cpu', roles: ['admin', 'analyst', 'cfo', 'auditor'], fr: 'FR-M3-01/03/05' },
    component: () => import('@/views/P06AgentManageView.vue'),
  },
  {
    path: '/p-04',
    name: 'P04',
    meta: { pageId: 'P-04', title: '公开数据源与归档', group: 'AI 智能体与数据', icon: 'Connection', roles: ['admin', 'analyst', 'auditor'], fr: 'FR-M2-01/02/04/05' },
    component: () => import('@/views/P04DataSourceView.vue'),
  },
  {
    path: '/p-05',
    name: 'P05',
    meta: { pageId: 'P-05', title: '数据质量看板', group: 'AI 智能体与数据', icon: 'Checked', roles: ['admin', 'analyst', 'auditor', 'cfo'], fr: 'FR-M2-03/05' },
    component: () => import('@/views/P05DataQualityView.vue'),
  },

  // 4. 系统治理与消息
  {
    path: '/p-18',
    name: 'P18',
    meta: { pageId: 'P-18', title: '公告与消息中心', group: '系统治理与消息', icon: 'Bell', fr: 'FR-M10-02' },
    component: () => import('@/views/P18AnnouncementView.vue'),
  },
  {
    path: '/p-17',
    name: 'P17',
    meta: { pageId: 'P-17', title: '操作审计日志', group: '系统治理与消息', icon: 'Tickets', roles: ['auditor', 'admin', 'cfo'], fr: 'FR-M1-04' },
    component: () => import('@/views/P17AuditLogView.vue'),
  },
  {
    path: '/p-03',
    name: 'P03',
    meta: { pageId: 'P-03', title: '组织与权限管理', group: '系统治理与消息', icon: 'UserFilled', roles: ['admin', 'cfo', 'auditor'], fr: 'FR-M1-02/03' },
    component: () => import('@/views/P03OrgUsersView.vue'),
  },
  {
    path: '/p-15',
    name: 'P15',
    meta: { pageId: 'P-15', title: '参数与脱敏策略', group: '系统治理与消息', icon: 'Setting', roles: ['admin', 'cfo', 'auditor'], fr: 'FR-M10-03, FR-M1-05' },
    component: () => import('@/views/P15SystemParamView.vue'),
  },
  {
    path: '/p-16',
    name: 'P16',
    meta: { pageId: 'P-16', title: '统一数据字典', group: '系统治理与消息', icon: 'Collection', roles: ['admin', 'analyst', 'cfo', 'ir', 'auditor'], fr: 'FR-M10-04' },
    component: () => import('@/views/P16DictionaryView.vue'),
  },
];

const routes: RouteRecordRaw[] = [
  { path: '/', redirect: '/p-01' },
  ...PAGE_ROUTES.map((r) => ({
    path: r.path,
    name: r.name,
    component: r.component,
    meta: r.meta as unknown as Record<string, unknown>,
  })),
];

const router = createRouter({
  history: createWebHashHistory(),
  routes,
  scrollBehavior: () => ({ top: 0 }),
});

router.beforeEach((to) => {
  const auth = useAuthStore();
  const meta = to.meta as Partial<PageMeta>;
  const isPublic = Boolean(meta.public);
  if (!isPublic && !auth.isLoggedIn) {
    ElMessage.info('请先登录后进入业务工作台');
    return { path: '/p-02', query: { redirect: to.fullPath } };
  }
  if (!isPublic && auth.isLoggedIn && meta.roles && meta.roles.length > 0 && !meta.roles.includes(auth.roleCode)) {
    ElMessage.warning(`当前角色（${auth.roleName}）无权访问「${meta.title || to.path}」`);
    return { path: '/p-14' };
  }
  return true;
});

export default router;
