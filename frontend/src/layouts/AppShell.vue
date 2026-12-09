<template>
  <div class="shell" :class="{ collapsed: sidebarCollapsed }">
    <aside class="sidebar" :class="{ open: mobileMenuOpen }">
      <div class="brand" @click="router.push('/p-01')">
        <span class="brandmark">析</span>
        <div v-if="!sidebarCollapsed" class="brand-text">
          <strong>智析财务 AI</strong>
          <span>MULTI-COMPANY FIN-AGENT</span>
        </div>
      </div>

      <div v-if="!sidebarCollapsed" class="company-box">
        <div class="company-head">
          <strong>多公司真实财报池</strong>
          <span class="stock-chip">{{ companyStore.companies.length }} 家 A 股</span>
        </div>
        <small>
          {{ companyStore.currentCompany
            ? `聚焦：${companyStore.currentCompany.short_name} (${companyStore.currentCompany.stock_code})`
            : '当前视角：全部公司总览' }}
        </small>
        <small class="pool-sub">{{ companyStore.currentPeriodLabel }} · 公开年报/季报披露源</small>
        <div class="company-quick-pills">
          <button
            type="button"
            class="pool-pill"
            :class="{ active: companyStore.selectedCompanyId === null }"
            @click="onQuickSwitchCompany(null)"
          >
            全部总览
          </button>
          <button
            v-for="c in companyStore.companies"
            :key="c.company_id"
            type="button"
            class="pool-pill"
            :class="{ active: companyStore.selectedCompanyId === c.company_id }"
            @click="onQuickSwitchCompany(c.company_id)"
            :title="`${c.company_name} (${c.stock_code})`"
          >
            {{ c.short_name || c.company_name }}
          </button>
        </div>
      </div>

      <div v-if="!sidebarCollapsed && auth.isLoggedIn" class="nav-mode-row">
        <span class="nav-mode-label">按当前角色视图</span>
        <el-switch v-model="showAllModules" size="small" active-text="全部" inactive-text="角色" inline-prompt />
      </div>

      <nav class="nav-list">
        <div v-for="grp in groupedRoutes" :key="grp.group" class="nav-section">
          <button
            v-if="!sidebarCollapsed"
            type="button"
            class="nav-group-btn"
            @click="toggleGroup(grp.group)"
          >
            <span>{{ grp.group }}</span>
            <el-icon class="grp-arrow" :class="{ rotated: collapsedGroups[grp.group] }">
              <ArrowDown />
            </el-icon>
          </button>
          <div v-else class="nav-divider"></div>

          <div v-show="sidebarCollapsed || !collapsedGroups[grp.group]" class="nav-items">
            <el-tooltip
              v-for="item in grp.items"
              :key="item.path"
              :content="item.meta.title"
              placement="right"
              :disabled="!sidebarCollapsed"
            >
              <router-link
                :to="item.path"
                class="nav-item"
                :class="{
                  active: route.path === item.path,
                  dimmed: !item.meta.public && !auth.isLoggedIn,
                }"
                @click="mobileMenuOpen = false"
              >
                <el-icon class="nav-icon">
                  <component :is="item.meta.icon" />
                </el-icon>
                <span v-if="!sidebarCollapsed" class="nav-title">{{ item.meta.title }}</span>
              </router-link>
            </el-tooltip>
          </div>
        </div>
      </nav>

      <div class="aside-foot">
        <button type="button" class="collapse-btn" @click="sidebarCollapsed = !sidebarCollapsed">
          <el-icon><component :is="sidebarCollapsed ? 'Expand' : 'Fold'" /></el-icon>
          <span v-if="!sidebarCollapsed">收起导航栏</span>
        </button>
      </div>
    </aside>

    <div v-if="mobileMenuOpen" class="mobile-mask" @click="mobileMenuOpen = false"></div>

    <div class="main-col">
      <header class="topbar">
        <div class="topbar-left">
          <button class="menu-btn" type="button" @click="mobileMenuOpen = !mobileMenuOpen">
            <el-icon><Menu /></el-icon>
          </button>
          <div class="crumb">
            <span class="crumb-group">{{ currentMeta?.group || '总览与决策' }}</span>
            <span class="sep">/</span>
            <strong class="crumb-title">{{ currentMeta?.title }}</strong>
          </div>
        </div>

        <div class="topbar-right">
          <!-- 全局公司视角选择器 -->
          <el-select
            :model-value="companySelectValue"
            size="small"
            class="global-company-select"
            placeholder="切换公司视角"
            @change="onCompanySelectChange"
          >
            <el-option label="全部公司总览" value="ALL">
              <div class="company-opt">
                <span>全部公司总览</span>
                <span class="opt-code">{{ companyStore.companies.length }}家</span>
              </div>
            </el-option>
            <el-option
              v-for="c in companyStore.companies"
              :key="c.company_id"
              :label="`${c.short_name || c.company_name} (${c.stock_code})`"
              :value="c.company_id"
            >
              <div class="company-opt">
                <span>{{ c.short_name || c.company_name }}</span>
                <span class="opt-code">{{ c.stock_code }}</span>
              </div>
            </el-option>
          </el-select>

          <!-- 全局报告期切换 -->
          <el-select
            :model-value="companyStore.selectedPeriod"
            size="small"
            class="global-period-select"
            placeholder="报告期"
            @change="onPeriodSelectChange"
          >
            <el-option
              v-for="p in companyStore.availablePeriods"
              :key="p.period"
              :label="`${p.label} (${p.period})`"
              :value="p.period"
            />
          </el-select>

          <span class="status-pill" :class="{ offline: !backendHealthy }">
            <i class="dot"></i>
            {{ backendHealthy ? '服务在线' : '连接检测中' }}
          </span>

          <el-badge :value="unreadCount" :hidden="unreadCount === 0" :max="99">
            <el-button circle size="small" @click="router.push('/p-18')" title="公告与消息中心">
              <el-icon><Bell /></el-icon>
            </el-button>
          </el-badge>

          <el-dropdown v-if="auth.isLoggedIn" trigger="click" @command="onUserCommand">
            <div class="user-trigger">
              <span class="avatar">{{ auth.user!.real_name.slice(0, 1) }}</span>
              <div class="user-meta">
                <strong>{{ auth.user!.real_name }}</strong>
                <small>{{ auth.user!.role_name }}</small>
              </div>
              <el-icon class="el-icon--right"><ArrowDown /></el-icon>
            </div>
            <template #dropdown>
              <el-dropdown-menu>
                <el-dropdown-item disabled>账号：{{ auth.user!.username }}</el-dropdown-item>
                <el-dropdown-item command="switch">切换角色账号</el-dropdown-item>
                <el-dropdown-item command="notices">消息中心 ({{ unreadCount }} 未读)</el-dropdown-item>
                <el-dropdown-item divided command="logout">退出登录</el-dropdown-item>
              </el-dropdown-menu>
            </template>
          </el-dropdown>

          <el-button v-else type="primary" size="small" @click="router.push('/p-02')">登录系统</el-button>
        </div>
      </header>

      <main class="content">
        <slot />
      </main>

      <footer class="footer">
        <span>真实 A 股上市公司公开披露财务报表数据（巨潮资讯 / 交易所年报与季报）</span>
        <span>·</span>
        <span>AI 辅助分析与解读，不构成任何投资建议</span>
      </footer>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { NAV_GROUP_ORDER, PAGE_ROUTES, type PageMeta } from '@/router';
import { useAuthStore } from '@/stores/auth';
import { useCompanyStore } from '@/stores/company';
import http, { unwrap } from '@/api/http';
import { ElMessage } from 'element-plus';
import axios from 'axios';

const route = useRoute();
const router = useRouter();
const auth = useAuthStore();
const companyStore = useCompanyStore();

const mobileMenuOpen = ref(false);
const sidebarCollapsed = ref(false);
const showAllModules = ref(false);
const backendHealthy = ref(false);
const unreadCount = ref(0);
const collapsedGroups = reactive<Record<string, boolean>>({});

const currentMeta = computed(() => route.meta as unknown as PageMeta);

const companySelectValue = computed<string | number>(() =>
  companyStore.selectedCompanyId === null ? 'ALL' : companyStore.selectedCompanyId
);

const groupedRoutes = computed(() => {
  const role = auth.roleCode;
  const visible = PAGE_ROUTES.filter((r) => {
    if (r.meta.hideInNav) return false;
    if (!auth.isLoggedIn || showAllModules.value) return true;
    if (!r.meta.roles || r.meta.roles.length === 0) return true;
    return r.meta.roles.includes(role);
  });

  return NAV_GROUP_ORDER.map((group) => ({
    group,
    items: visible.filter((r) => r.meta.group === group),
  })).filter((g) => g.items.length > 0);
});

function toggleGroup(group: string) {
  collapsedGroups[group] = !collapsedGroups[group];
}

function onCompanySelectChange(val: string | number) {
  if (val === 'ALL') {
    companyStore.setCompany(null);
  } else {
    companyStore.setCompany(Number(val));
  }
}

function onQuickSwitchCompany(id: number | null) {
  companyStore.setCompany(id);
}

function onPeriodSelectChange(period: string) {
  companyStore.setPeriod(period);
}

async function checkHealthAndSync() {
  try {
    await axios.get('/health', { timeout: 3000 });
    backendHealthy.value = true;
  } catch {
    backendHealthy.value = false;
  }

  await companyStore.ensureLoaded();

  try {
    const ov = await unwrap<{
      unread_count?: number;
      all_available_periods?: Array<{ period: string; report_type?: string; label?: string } | string>;
      available_periods?: Array<{ period: string; report_type?: string; label?: string } | string>;
    }>(
      http.get('/overview', {
        params: { period: companyStore.selectedPeriod, report_type: companyStore.reportType },
      })
    );
    unreadCount.value = ov.unread_count ?? 0;
    const periodsToSync =
      Array.isArray(ov.all_available_periods) && ov.all_available_periods.length > 0
        ? ov.all_available_periods
        : ov.available_periods;
    if (Array.isArray(periodsToSync) && periodsToSync.length > 0) {
      companyStore.syncPeriodsFromApi(periodsToSync);
    }
  } catch {
    // Ignore when backend is offline or unauthenticated
  }
}

async function onUserCommand(cmd: string) {
  if (cmd === 'switch') {
    await auth.logout();
    router.push('/p-02');
  } else if (cmd === 'notices') {
    router.push('/p-18');
  } else if (cmd === 'logout') {
    await auth.logout();
    ElMessage.success('已安全退出登录');
    router.push('/p-01');
  }
}

watch(
  () => route.path,
  () => {
    checkHealthAndSync();
  }
);

onMounted(checkHealthAndSync);
</script>

<style scoped>
.shell {
  display: flex;
  min-height: 100vh;
}
.sidebar {
  width: 256px;
  flex-shrink: 0;
  background: linear-gradient(180deg, #0B1F3B 0%, #112A4E 100%);
  color: #CBD5E1;
  display: flex;
  flex-direction: column;
  position: sticky;
  top: 0;
  height: 100vh;
  transition: width 0.2s ease;
  z-index: 40;
}
.shell.collapsed .sidebar {
  width: 68px;
}
.brand {
  display: flex;
  align-items: center;
  gap: 11px;
  padding: 16px 16px 14px;
  cursor: pointer;
  border-bottom: 1px solid rgba(255, 255, 255, 0.08);
}
.shell.collapsed .brand {
  justify-content: center;
  padding: 16px 10px 14px;
}
.brandmark {
  width: 34px;
  height: 34px;
  border-radius: 9px;
  background: linear-gradient(135deg, #3B82F6, #1D4ED8);
  color: #fff;
  font-weight: 700;
  font-size: 17px;
  display: grid;
  place-items: center;
  flex-shrink: 0;
}
.brand-text strong {
  display: block;
  color: #fff;
  font-size: 15.5px;
  line-height: 1.2;
}
.brand-text span {
  display: block;
  font-size: 9px;
  letter-spacing: 0.9px;
  color: #94A3B8;
  margin-top: 2px;
}
.company-box {
  margin: 12px 12px 6px;
  padding: 10px 11px;
  background: rgba(255, 255, 255, 0.06);
  border: 1px solid rgba(255, 255, 255, 0.11);
  border-radius: 10px;
}
.company-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  color: #F8FAFC;
  font-size: 12.5px;
}
.stock-chip {
  font: 10px/1.2 ui-monospace, Consolas, monospace;
  color: #93C5FD;
  background: rgba(15, 23, 42, 0.55);
  padding: 2px 6px;
  border-radius: 4px;
}
.company-box small {
  display: block;
  margin-top: 4px;
  font-size: 11px;
  color: #CBD5E1;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.company-box small.pool-sub {
  color: #94A3B8;
  font-size: 10.5px;
  margin-top: 2px;
}
.company-quick-pills {
  display: flex;
  flex-wrap: wrap;
  gap: 5px;
  margin-top: 8px;
}
.pool-pill {
  border: 1px solid rgba(255, 255, 255, 0.14);
  background: rgba(15, 23, 42, 0.32);
  color: #CBD5E1;
  font-size: 10.5px;
  padding: 2px 7px;
  border-radius: 999px;
  cursor: pointer;
  transition: all 0.15s;
}
.pool-pill:hover {
  border-color: #60A5FA;
  color: #FFFFFF;
}
.pool-pill.active {
  background: #2563EB;
  border-color: #3B82F6;
  color: #FFFFFF;
  font-weight: 600;
}
.nav-mode-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 8px 16px 2px;
}
.nav-mode-label {
  font-size: 11.5px;
  color: #94A3B8;
}
.nav-list {
  flex: 1;
  overflow-y: auto;
  padding: 6px 0 12px;
}
.nav-section {
  margin-bottom: 4px;
}
.nav-group-btn {
  width: 100%;
  background: transparent;
  border: none;
  color: #94A3B8;
  font-size: 11.5px;
  font-weight: 600;
  letter-spacing: 0.4px;
  padding: 10px 16px 5px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  cursor: pointer;
}
.nav-group-btn:hover {
  color: #E2E8F0;
}
.grp-arrow {
  font-size: 11px;
  transition: transform 0.2s;
}
.grp-arrow.rotated {
  transform: rotate(-90deg);
}
.nav-divider {
  height: 1px;
  margin: 8px 14px;
  background: rgba(255, 255, 255, 0.08);
}
.nav-item {
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 8px 14px;
  margin: 2px 10px;
  border-radius: 8px;
  color: #CBD5E1;
  text-decoration: none;
  font-size: 13.5px;
  transition: background 0.15s, color 0.15s;
}
.shell.collapsed .nav-item {
  justify-content: center;
  padding: 10px 0;
  margin: 3px 10px;
}
.nav-icon {
  font-size: 16px;
  flex-shrink: 0;
  opacity: 0.88;
}
.nav-item:hover {
  background: rgba(255, 255, 255, 0.09);
  color: #FFFFFF;
}
.nav-item.active {
  background: #2563EB;
  color: #FFFFFF;
  font-weight: 600;
  box-shadow: 0 2px 8px rgba(37, 99, 235, 0.35);
}
.nav-item.dimmed {
  opacity: 0.55;
}
.aside-foot {
  border-top: 1px solid rgba(255, 255, 255, 0.08);
  padding: 10px;
}
.collapse-btn {
  width: 100%;
  background: rgba(255, 255, 255, 0.05);
  border: none;
  color: #CBD5E1;
  border-radius: 7px;
  padding: 8px 10px;
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  cursor: pointer;
  font-size: 12.5px;
}
.collapse-btn:hover {
  background: rgba(255, 255, 255, 0.12);
  color: #fff;
}
.main-col {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
}
.topbar {
  min-height: 60px;
  background: rgba(255, 255, 255, 0.94);
  backdrop-filter: blur(8px);
  border-bottom: 1px solid var(--line);
  padding: 8px 22px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  flex-wrap: wrap;
  position: sticky;
  top: 0;
  z-index: 25;
}
.topbar-left {
  display: flex;
  align-items: center;
  gap: 10px;
}
.menu-btn {
  display: none;
  border: 1px solid var(--line);
  background: #fff;
  border-radius: 7px;
  padding: 5px 8px;
  cursor: pointer;
}
.crumb {
  display: flex;
  align-items: center;
  gap: 8px;
  font-size: 13.5px;
}
.crumb-group {
  color: var(--muted);
}
.sep {
  color: #CBD5E1;
}
.crumb-title {
  color: var(--ink);
  font-weight: 600;
}
.topbar-right {
  display: flex;
  align-items: center;
  gap: 10px;
  flex-wrap: wrap;
}
.global-company-select {
  width: 215px;
}
.global-period-select {
  width: 170px;
}
.company-opt {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  width: 100%;
}
.opt-code {
  font: 11px/1.2 ui-monospace, Consolas, monospace;
  color: var(--muted);
}
.status-pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 12px;
  padding: 4px 10px;
  border-radius: 999px;
  background: var(--emerald-bg);
  color: var(--emerald);
  font-weight: 500;
}
.status-pill.offline {
  background: var(--amber-bg);
  color: var(--amber);
}
.dot {
  width: 6px;
  height: 6px;
  border-radius: 50%;
  background: currentColor;
}
.user-trigger {
  display: flex;
  align-items: center;
  gap: 9px;
  cursor: pointer;
  padding: 4px 8px;
  border-radius: 8px;
  transition: background 0.15s;
}
.user-trigger:hover {
  background: var(--line-soft);
}
.avatar {
  width: 32px;
  height: 32px;
  border-radius: 50%;
  background: var(--navy);
  color: #fff;
  display: grid;
  place-items: center;
  font-weight: 600;
  font-size: 13px;
}
.user-meta strong {
  display: block;
  font-size: 13px;
  line-height: 1.2;
  color: var(--ink);
}
.user-meta small {
  display: block;
  font-size: 11px;
  color: var(--muted);
}
.content {
  flex: 1;
  padding: 22px 26px 32px;
}
.footer {
  border-top: 1px solid var(--line);
  background: #FFFFFF;
  padding: 10px 24px;
  font-size: 12px;
  color: var(--muted);
  display: flex;
  justify-content: center;
  flex-wrap: wrap;
  gap: 8px;
}
.mobile-mask {
  display: none;
}

@media (max-width: 1100px) {
  .global-company-select {
    width: 175px;
  }
  .global-period-select {
    width: 145px;
  }
  .status-pill {
    display: none;
  }
}

@media (max-width: 992px) {
  .menu-btn {
    display: inline-flex;
  }
  .sidebar {
    position: fixed;
    left: -270px;
    transition: left 0.2s ease;
  }
  .sidebar.open {
    left: 0;
  }
  .mobile-mask {
    display: block;
    position: fixed;
    inset: 0;
    background: rgba(15, 23, 42, 0.45);
    z-index: 35;
  }
  .user-meta {
    display: none;
  }
}
</style>
