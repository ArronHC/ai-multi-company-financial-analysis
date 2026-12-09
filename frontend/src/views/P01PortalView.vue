<template>
  <div class="page-wrap">
    <!-- 顶部总览横幅 -->
    <div class="hero-banner">
      <div class="hero-copy">
        <span class="hero-kicker">AI-AGENT MULTI-COMPANY FINANCIAL INTELLIGENCE · A 股上市公司公开财报</span>
        <h1>多上市公司财务报表总览与 AI 分析工作台</h1>
        <p>
          实时汇聚多家 A 股行业龙头公开披露的法定年报与季报，打通“公开财报同步 → 三大报表解析勾稽 → 多公司横向对比 → 跨公司风险预警 → 多公司智能问答 → 报告生成”全链路闭环
        </p>
        <div class="hero-actions">
          <el-button type="primary" size="large" @click="goOverviewDashboard">进入多公司驾驶舱</el-button>
          <el-button size="large" @click="router.push('/p-09')">多公司指标对比</el-button>
          <el-button size="large" @click="router.push('/p-11')">AI 多公司问答</el-button>
          <el-button v-if="!auth.isLoggedIn" type="success" size="large" plain @click="router.push('/p-02')">
            登录 / 切换角色
          </el-button>
        </div>
      </div>
      <div class="hero-status">
        <div class="stat-pill">
          <strong>{{ kpi?.company_count ?? companies.length ?? '—' }} 家</strong>
          <span>已纳管真实上市公司</span>
        </div>
        <div class="stat-pill">
          <strong>{{ periodLabel }}</strong>
          <span>当前总览报告期</span>
        </div>
        <div class="stat-pill">
          <strong>{{ kpi?.reconciled_statement_count ?? '—' }} 份</strong>
          <span>已勾稽生效报表</span>
        </div>
      </div>
    </div>

    <!-- 多公司汇总 KPI 大盘 -->
    <div class="kpi-grid" v-loading="loading">
      <KpiCard
        label="覆盖上市公司"
        :value="kpi?.company_count ?? '—'"
        unit="家"
        :badge="periodLabel"
        badge-type="primary"
        tone="primary"
        :hint="`已勾稽生效报表 ${kpi?.reconciled_statement_count ?? '—'} 份`"
        clickable
        @click="goOverviewDashboard"
      />
      <KpiCard
        label="合计营业收入"
        :value="revParts.value"
        :unit="revParts.unit"
        :badge="periodLabel"
        tone="primary"
        hint="合并利润表营业收入汇总"
        clickable
        @click="router.push('/p-09')"
      />
      <KpiCard
        label="合计归母净利润"
        :value="profitParts.value"
        :unit="profitParts.unit"
        :badge="periodLabel"
        :tone="(kpi?.total_parent_net_profit ?? 0) < 0 ? 'danger' : 'success'"
        hint="归属于母公司股东的净利润汇总"
        clickable
        @click="router.push('/p-09')"
      />
      <KpiCard
        label="合计资产总计"
        :value="assetParts.value"
        :unit="assetParts.unit"
        :badge="periodLabel"
        tone="primary"
        hint="资产负债表资产总计汇总"
        clickable
        @click="goOverviewDashboard"
      />
      <KpiCard
        label="合计经营现金流"
        :value="ocfParts.value"
        :unit="ocfParts.unit"
        :badge="periodLabel"
        :tone="(kpi?.total_ocf ?? 0) < 0 ? 'warning' : 'success'"
        hint="经营活动产生的现金流量净额汇总"
        clickable
        @click="router.push('/p-09')"
      />
      <KpiCard
        label="平均毛利率"
        :value="fmtNum(kpi?.avg_gross_margin)"
        :unit="kpi?.avg_gross_margin !== null && kpi?.avg_gross_margin !== undefined ? '%' : ''"
        badge="均值"
        tone="success"
        :hint="`平均 ROE ${fmtPct(kpi?.avg_roe)}`"
        clickable
        @click="router.push('/p-09')"
      />
      <KpiCard
        label="平均资产负债率"
        :value="fmtNum(avgDebtRatio)"
        :unit="avgDebtRatio !== null ? '%' : ''"
        badge="杠杆"
        :tone="(avgDebtRatio ?? 0) > 65 ? 'warning' : 'default'"
        hint="样本公司资产负债率算术均值"
        clickable
        @click="router.push('/p-12')"
      />
      <KpiCard
        label="活跃风险预警"
        :value="kpi?.active_alert_count ?? '—'"
        unit="条"
        :badge="(kpi?.active_alert_count ?? 0) > 0 ? '需关注' : '平稳'"
        :badge-type="(kpi?.active_alert_count ?? 0) > 0 ? 'danger' : 'success'"
        :tone="(kpi?.active_alert_count ?? 0) > 0 ? 'danger' : 'success'"
        hint="点击进入跨公司风险预警中心"
        clickable
        @click="router.push('/p-10')"
      />
    </div>

    <!-- 多上市公司真实财报总览卡片矩阵 -->
    <div class="surface-card">
      <div class="section-head">
        <div>
          <h2>上市公司真实财报总览（{{ periodLabel }}）</h2>
          <span class="section-sub">点击任意公司下钻单公司驾驶舱，或直达该公司三大真实报表明细</span>
        </div>
        <div class="toolbar-group">
          <el-segmented
            v-model="companyViewMode"
            size="small"
            :options="[
              { label: '总览卡片', value: 'cards' },
              { label: '排行明细表', value: 'table' },
            ]"
          />
          <el-button size="small" @click="loadOverview">刷新</el-button>
        </div>
      </div>

      <el-empty v-if="!loading && companies.length === 0" description="暂无该报告期的上市公司财报数据，请切换报告期或同步公开财报" />

      <!-- 卡片模式 -->
      <div v-else-if="companyViewMode === 'cards'" class="company-cards-grid">
        <div
          v-for="c in companies"
          :key="c.company_id"
          class="company-card"
          @click="openCompanyDashboard(c)"
        >
          <div class="cc-top">
            <div>
              <div class="cc-title">
                <strong>{{ c.short_name || c.company_name }}</strong>
                <span class="mono-chip">{{ c.stock_code }}</span>
              </div>
              <div class="cc-tags">
                <el-tag size="small" effect="plain">{{ formatExchange(c.exchange, c.stock_code) }}</el-tag>
                <el-tag v-if="c.industry_name" size="small" type="info" effect="plain">{{ c.industry_name }}</el-tag>
              </div>
            </div>
            <el-tag
              v-if="getRiskLevel(c)"
              :type="riskTagType(getRiskLevel(c), getAlertCount(c))"
              size="small"
              effect="light"
            >
              {{ getRiskScore(c) !== null ? `${getRiskScore(c)} · ${getRiskLevel(c)}` : getRiskLevel(c) }}
            </el-tag>
          </div>

          <div class="cc-metrics">
            <div class="cc-metric">
              <span>营业收入</span>
              <strong class="tabular">{{ formatWanToYi(getCompanyMetric(c, 'REV')) }}</strong>
            </div>
            <div class="cc-metric">
              <span>归母净利润</span>
              <strong
                class="tabular"
                :class="{ neg: Number(getCompanyMetric(c, 'PARENT_NET_PROFIT')) < 0 }"
              >
                {{ formatWanToYi(getCompanyMetric(c, 'PARENT_NET_PROFIT')) }}
              </strong>
            </div>
            <div class="cc-metric">
              <span>毛利率</span>
              <strong class="tabular">{{ fmtPct(getCompanyMetric(c, 'GROSS_MARGIN')) }}</strong>
            </div>
            <div class="cc-metric">
              <span>ROE</span>
              <strong
                class="tabular"
                :class="{ neg: Number(getCompanyMetric(c, 'ROE')) < 0 }"
              >
                {{ fmtPct(getCompanyMetric(c, 'ROE')) }}
              </strong>
            </div>
            <div class="cc-metric">
              <span>资产负债率</span>
              <strong class="tabular">{{ fmtPct(getCompanyMetric(c, 'DEBT_ASSET_RATIO')) }}</strong>
            </div>
            <div class="cc-metric">
              <span>经营现金流</span>
              <strong class="tabular">{{ formatWanToYi(getCompanyMetric(c, 'OCF')) }}</strong>
            </div>
          </div>

          <div class="cc-foot">
            <span class="cc-source" :title="c.source_name || '交易所公开财报'">
              来源：{{ c.source_name || '交易所公开财报' }}
            </span>
            <div class="cc-actions" @click.stop>
              <el-button size="small" link type="primary" @click="openCompanyDashboard(c)">驾驶舱</el-button>
              <el-button size="small" link type="success" @click="openCompanyStatements(c)">三大报表</el-button>
            </div>
          </div>
        </div>
      </div>

      <!-- 表格排行模式 -->
      <el-table v-else :data="companies" size="small" @row-click="openCompanyDashboard" style="cursor: pointer">
        <el-table-column label="上市公司" min-width="170" fixed>
          <template #default="{ row }">
            <div style="font-weight: 600">{{ row.short_name || row.company_name }}</div>
            <div class="section-sub">{{ row.stock_code }} · {{ formatExchange(row.exchange, row.stock_code) }}</div>
          </template>
        </el-table-column>
        <el-table-column prop="industry_name" label="所属行业" width="125" show-overflow-tooltip />
        <el-table-column label="营业收入" width="130" align="right">
          <template #default="{ row }">
            <span class="tabular" style="font-weight: 600">{{ formatWanToYi(getCompanyMetric(row, 'REV')) }}</span>
          </template>
        </el-table-column>
        <el-table-column label="归母净利润" width="130" align="right">
          <template #default="{ row }">
            <span
              class="tabular"
              :style="{ fontWeight: 600, color: Number(getCompanyMetric(row, 'PARENT_NET_PROFIT')) < 0 ? 'var(--danger)' : 'var(--ink)' }"
            >
              {{ formatWanToYi(getCompanyMetric(row, 'PARENT_NET_PROFIT')) }}
            </span>
          </template>
        </el-table-column>
        <el-table-column label="经营现金流" width="130" align="right">
          <template #default="{ row }">
            <span class="tabular">{{ formatWanToYi(getCompanyMetric(row, 'OCF')) }}</span>
          </template>
        </el-table-column>
        <el-table-column label="毛利率" width="95" align="right">
          <template #default="{ row }"><span class="tabular">{{ fmtPct(getCompanyMetric(row, 'GROSS_MARGIN')) }}</span></template>
        </el-table-column>
        <el-table-column label="ROE" width="90" align="right">
          <template #default="{ row }"><span class="tabular">{{ fmtPct(getCompanyMetric(row, 'ROE')) }}</span></template>
        </el-table-column>
        <el-table-column label="资产负债率" width="105" align="right">
          <template #default="{ row }"><span class="tabular">{{ fmtPct(getCompanyMetric(row, 'DEBT_ASSET_RATIO')) }}</span></template>
        </el-table-column>
        <el-table-column label="风险预警" width="95" align="center">
          <template #default="{ row }">
            <el-tag :type="getAlertCount(row) > 0 ? 'danger' : 'success'" size="small" effect="light">
              {{ getAlertCount(row) }} 条
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column label="公开来源" min-width="140" show-overflow-tooltip>
          <template #default="{ row }">{{ row.source_name || '交易所公开财报' }}</template>
        </el-table-column>
        <el-table-column label="操作" width="145" fixed="right">
          <template #default="{ row }">
            <el-button size="small" link type="primary" @click.stop="openCompanyDashboard(row)">驾驶舱</el-button>
            <el-button size="small" link type="success" @click.stop="openCompanyStatements(row)">看报表</el-button>
          </template>
        </el-table-column>
      </el-table>
    </div>

    <!-- 多公司核心财务指标对比图表 -->
    <div class="two-col-grid">
      <div class="surface-card">
        <div class="section-head">
          <div>
            <h2>多公司规模与现金流对比（{{ periodLabel }}）</h2>
            <span class="section-sub">单位：亿元（后端万元自动换算）</span>
          </div>
        </div>
        <EChartBox :option="scaleChartOption" :height="290" />
      </div>

      <div class="surface-card">
        <div class="section-head">
          <div>
            <h2>多公司盈利与杠杆质量对比（{{ periodLabel }}）</h2>
            <span class="section-sub">单位：%</span>
          </div>
        </div>
        <EChartBox :option="ratioChartOption" :height="290" />
      </div>
    </div>

    <!-- 业务快捷入口与最新公告 -->
    <div class="two-col-grid">
      <div class="surface-card">
        <div class="section-head">
          <h2>核心分析链路入口</h2>
          <span class="section-sub">覆盖多公司总览至单公司下钻全流程</span>
        </div>
        <div class="quick-grid">
          <div v-for="q in quickLinks" :key="q.path" class="quick-tile" @click="router.push(q.path)">
            <div class="quick-icon">
              <el-icon><component :is="q.icon" /></el-icon>
            </div>
            <div>
              <strong>{{ q.title }}</strong>
              <p>{{ q.desc }}</p>
            </div>
          </div>
        </div>
      </div>

      <div class="surface-card">
        <div class="section-head">
          <h2>最新公告与风险动态</h2>
          <el-button link type="primary" @click="router.push('/p-18')">查看全部 →</el-button>
        </div>
        <el-table :data="announcements" v-loading="loading" size="small">
          <el-table-column prop="title" label="标题" min-width="180" show-overflow-tooltip />
          <el-table-column label="分类" width="96">
            <template #default="{ row }">
              <el-tag size="small" effect="plain">{{ NOTICE_TYPE_LABELS[row.notice_type] || row.notice_type }}</el-tag>
            </template>
          </el-table-column>
          <el-table-column prop="published_at" label="发布时间" width="155" />
        </el-table>
      </div>
    </div>

    <div class="notice-bar">
      <span>
        <strong>公开财报声明：</strong>本系统展示 A 股上市公司公开披露的法定年度报告与季度报告数据，所有财务数值均标明计量单位，缺失项以“—”展示；AI 辅助解读不构成任何投资建议。
      </span>
      <el-button v-if="!auth.isLoggedIn" size="small" type="primary" plain @click="router.push('/p-02')">
        立即登录体验完整功能
      </el-button>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import type { EChartsOption } from 'echarts';
import { useAuthStore } from '@/stores/auth';
import { useCompanyStore } from '@/stores/company';
import http, { unwrap } from '@/api/http';
import KpiCard from '@/components/KpiCard.vue';
import EChartBox from '@/components/EChartBox.vue';
import {
  NOTICE_TYPE_LABELS,
  fmtPct,
  formatExchange,
  formatPeriodLabel,
  formatWanToYi,
  formatWanToYiParts,
  getRiskLevel,
  getRiskScore,
  toSafeNumber,
  wanToYiNumber,
} from '@/utils/format';

const router = useRouter();
const auth = useAuthStore();
const companyStore = useCompanyStore();

const loading = ref(false);
const companyViewMode = ref<'cards' | 'table'>('cards');
const overview = ref<Record<string, any> | null>(null);

const kpi = computed(() => overview.value?.kpi_summary || null);
const companies = computed<Array<Record<string, any>>>(() =>
  Array.isArray(overview.value?.companies) ? overview.value!.companies : []
);
const announcements = computed<Array<Record<string, any>>>(() =>
  Array.isArray(overview.value?.announcements) ? overview.value!.announcements : []
);
const periodLabel = computed(() =>
  formatPeriodLabel(overview.value?.period || companyStore.selectedPeriod, overview.value?.report_type || companyStore.reportType)
);

const revParts = computed(() => formatWanToYiParts(kpi.value?.total_rev));
const profitParts = computed(() => formatWanToYiParts(kpi.value?.total_parent_net_profit));
const assetParts = computed(() => formatWanToYiParts(kpi.value?.total_assets));
const ocfParts = computed(() => formatWanToYiParts(kpi.value?.total_ocf));
const avgDebtRatio = computed<number | null>(() =>
  toSafeNumber(kpi.value?.avg_debt_ratio ?? kpi.value?.avg_debt_asset_ratio)
);

const quickLinks = [
  { title: '真实报表解析与口径', desc: '按公司与报告期查看三大法定报表、公开溯源与 CR-01 版本勾稽', path: '/p-08', icon: 'Document' },
  { title: '多公司指标横向对比', desc: '跨公司多期盈利、偿债、现金流矩阵对比与走势分析', path: '/p-09', icon: 'TrendCharts' },
  { title: '多公司 AI 智能问答', desc: '自然语言跨公司查数对比、引用溯源与规则引擎降级', path: '/p-11', icon: 'ChatDotRound' },
  { title: '智能报告中心', desc: '一键生成多公司总览对比报告与单公司专项财报分析', path: '/p-13', icon: 'Notebook' },
];

function fmtNum(val: unknown): string {
  if (val === null || val === undefined || val === '') return '—';
  const n = Number(val);
  return Number.isNaN(n) ? '—' : n.toFixed(2);
}

function getCompanyMetric(row: Record<string, any>, code: string): number | null {
  const m = row.metrics || row.summary_metrics || {};
  const st = row.statement_totals || {};
  if (m[code] !== undefined && m[code] !== null) return Number(m[code]);
  if (st[code] !== undefined && st[code] !== null) return Number(st[code]);
  return null;
}

function getAlertCount(row: Record<string, any>): number {
  return Number(row?.active_alert_count ?? row?.alert_count ?? 0) || 0;
}

function riskTagType(level?: string, alertCount?: number): 'success' | 'warning' | 'danger' | 'info' {
  if ((alertCount ?? 0) >= 2 || level?.includes('高')) return 'danger';
  if ((alertCount ?? 0) === 1 || level?.includes('中') || level?.includes('关注')) return 'warning';
  return 'success';
}

const scaleChartOption = computed<EChartsOption>(() => {
  const names = companies.value.map((c) => c.short_name || c.company_name);
  return {
    tooltip: {
      trigger: 'axis',
      axisPointer: { type: 'shadow' },
      valueFormatter: (val) => (val === null || val === undefined ? '—' : `${Number(val).toFixed(2)} 亿元`),
    },
    legend: { bottom: 2, data: ['营业收入(亿元)', '归母净利润(亿元)', '经营现金流(亿元)'] },
    grid: { left: 56, right: 20, top: 20, bottom: 54 },
    xAxis: { type: 'category', data: names },
    yAxis: { type: 'value', name: '亿元' },
    series: [
      {
        name: '营业收入(亿元)',
        type: 'bar',
        barMaxWidth: 28,
        data: companies.value.map((c) => wanToYiNumber(getCompanyMetric(c, 'REV'))),
        itemStyle: { color: '#14325C', borderRadius: [5, 5, 0, 0] },
      },
      {
        name: '归母净利润(亿元)',
        type: 'bar',
        barMaxWidth: 28,
        data: companies.value.map((c) => wanToYiNumber(getCompanyMetric(c, 'PARENT_NET_PROFIT'))),
        itemStyle: { color: '#2563EB', borderRadius: [5, 5, 0, 0] },
      },
      {
        name: '经营现金流(亿元)',
        type: 'bar',
        barMaxWidth: 28,
        data: companies.value.map((c) => wanToYiNumber(getCompanyMetric(c, 'OCF'))),
        itemStyle: { color: '#0F766E', borderRadius: [5, 5, 0, 0] },
      },
    ],
  };
});

const ratioChartOption = computed<EChartsOption>(() => {
  const names = companies.value.map((c) => c.short_name || c.company_name);
  return {
    tooltip: {
      trigger: 'axis',
      axisPointer: { type: 'shadow' },
      valueFormatter: (val) => (val === null || val === undefined ? '—' : `${Number(val).toFixed(2)}%`),
    },
    legend: { bottom: 2, data: ['毛利率(%)', 'ROE(%)', '资产负债率(%)'] },
    grid: { left: 52, right: 20, top: 20, bottom: 54 },
    xAxis: { type: 'category', data: names },
    yAxis: { type: 'value', axisLabel: { formatter: '{value}%' } },
    series: [
      {
        name: '毛利率(%)',
        type: 'bar',
        barMaxWidth: 26,
        data: companies.value.map((c) => getCompanyMetric(c, 'GROSS_MARGIN')),
        itemStyle: { color: '#0F766E', borderRadius: [5, 5, 0, 0] },
      },
      {
        name: 'ROE(%)',
        type: 'bar',
        barMaxWidth: 26,
        data: companies.value.map((c) => getCompanyMetric(c, 'ROE')),
        itemStyle: { color: '#2563EB', borderRadius: [5, 5, 0, 0] },
      },
      {
        name: '资产负债率(%)',
        type: 'line',
        smooth: true,
        symbolSize: 8,
        data: companies.value.map((c) => getCompanyMetric(c, 'DEBT_ASSET_RATIO')),
        itemStyle: { color: '#D97706' },
      },
    ],
  };
});

function goOverviewDashboard() {
  companyStore.setCompany(null);
  router.push('/p-14');
}

function openCompanyDashboard(row: Record<string, any>) {
  companyStore.setCompany(row.company_id);
  router.push('/p-14');
}

function openCompanyStatements(row: Record<string, any>) {
  companyStore.setCompany(row.company_id);
  router.push('/p-08');
}

async function loadOverview() {
  loading.value = true;
  try {
    await companyStore.ensureLoaded();
    const data = await unwrap<Record<string, any>>(
      http.get('/overview', {
        params: {
          period: companyStore.selectedPeriod,
          report_type: companyStore.reportType,
        },
      })
    );
    overview.value = data;
    const periodsToSync =
      Array.isArray(data.all_available_periods) && data.all_available_periods.length > 0
        ? data.all_available_periods
        : data.available_periods;
    if (Array.isArray(periodsToSync) && periodsToSync.length > 0) {
      companyStore.syncPeriodsFromApi(periodsToSync);
    }
  } catch {
    overview.value = null;
  } finally {
    loading.value = false;
  }
}

watch(
  () => [companyStore.selectedPeriod, companyStore.reportType],
  () => {
    loadOverview();
  }
);

onMounted(loadOverview);
</script>

<style scoped>
.hero-banner {
  background: linear-gradient(135deg, #0B1F3B 0%, #163A6C 58%, #1E4E8C 100%);
  color: #FFFFFF;
  border-radius: 14px;
  padding: 26px 28px;
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 22px;
}
.hero-kicker {
  font-size: 11px;
  letter-spacing: 1.1px;
  color: #93C5FD;
  font-weight: 600;
}
.hero-copy h1 {
  margin: 8px 0 8px;
  font-size: 24px;
  font-weight: 700;
}
.hero-copy p {
  margin: 0 0 18px;
  color: #CBD5E1;
  font-size: 13.5px;
  max-width: 650px;
}
.hero-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 10px;
}
.hero-status {
  display: flex;
  gap: 12px;
  flex-wrap: wrap;
}
.stat-pill {
  background: rgba(255, 255, 255, 0.1);
  border: 1px solid rgba(255, 255, 255, 0.16);
  border-radius: 10px;
  padding: 12px 16px;
  min-width: 118px;
}
.stat-pill strong {
  display: block;
  font-size: 18px;
  color: #FFFFFF;
}
.stat-pill span {
  font-size: 11.5px;
  color: #CBD5E1;
}
.company-cards-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(295px, 1fr));
  gap: 14px;
}
.company-card {
  border: 1px solid var(--line);
  border-radius: 11px;
  padding: 15px 16px;
  background: #FFFFFF;
  cursor: pointer;
  display: flex;
  flex-direction: column;
  gap: 12px;
  transition: transform 0.15s ease, box-shadow 0.15s ease, border-color 0.15s ease;
}
.company-card:hover {
  transform: translateY(-2px);
  border-color: var(--accent);
  box-shadow: 0 8px 20px rgba(15, 23, 42, 0.07);
}
.cc-top {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  gap: 8px;
}
.cc-title {
  display: flex;
  align-items: center;
  gap: 8px;
  font-size: 15.5px;
  color: var(--ink);
}
.cc-tags {
  margin-top: 6px;
  display: flex;
  gap: 6px;
  flex-wrap: wrap;
}
.cc-metrics {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 9px 12px;
  padding: 10px 12px;
  background: #F8FAFC;
  border-radius: 8px;
}
.cc-metric span {
  display: block;
  font-size: 11.5px;
  color: var(--muted);
}
.cc-metric strong {
  display: block;
  font-size: 13.5px;
  color: var(--ink);
  margin-top: 1px;
}
.cc-metric strong.neg {
  color: var(--danger);
}
.cc-foot {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 8px;
  padding-top: 4px;
  border-top: 1px solid var(--line-soft);
}
.cc-source {
  font-size: 11.5px;
  color: var(--muted);
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.cc-actions {
  display: flex;
  gap: 4px;
  flex-shrink: 0;
}
.quick-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 12px;
}
.quick-tile {
  border: 1px solid var(--line);
  border-radius: 10px;
  padding: 14px;
  display: flex;
  gap: 12px;
  align-items: flex-start;
  cursor: pointer;
  transition: all 0.15s;
}
.quick-tile:hover {
  border-color: var(--accent);
  background: var(--accent-soft);
}
.quick-icon {
  width: 36px;
  height: 36px;
  border-radius: 9px;
  background: var(--accent-soft);
  color: var(--navy);
  display: grid;
  place-items: center;
  font-size: 18px;
  flex-shrink: 0;
}
.quick-tile strong {
  display: block;
  font-size: 14px;
  color: var(--ink);
}
.quick-tile p {
  margin: 4px 0 0;
  font-size: 12px;
  color: var(--muted);
}
@media (max-width: 640px) {
  .quick-grid {
    grid-template-columns: 1fr;
  }
}
</style>
