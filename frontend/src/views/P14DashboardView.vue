<template>
  <div class="page-wrap">
    <PageHeader
      :title="isMultiMode ? '多公司财务总览驾驶舱' : `${activeCompanyName} · 单公司财务驾驶舱`"
      :subtitle="
        isMultiMode
          ? '多上市公司跨期趋势对比、盈利-杠杆分布、排行榜与跨公司风险监控总览'
          : '单家上市公司核心指标监控、三大报表总额、历年趋势与风险预警深度下钻'
      "
      code="P-14"
    >
      <template #actions>
        <el-segmented
          :model-value="isMultiMode ? 'multi' : 'single'"
          :options="[
            { label: '多公司总览模式', value: 'multi' },
            { label: '单公司聚焦模式', value: 'single' },
          ]"
          @change="onModeSwitch"
        />
        <el-select
          v-if="!isMultiMode"
          :model-value="companyStore.effectiveCompanyId"
          style="width: 210px"
          @change="(val: number) => companyStore.setCompany(val)"
        >
          <el-option
            v-for="c in companyStore.companies"
            :key="c.company_id"
            :label="`${c.short_name || c.company_name} (${c.stock_code})`"
            :value="c.company_id"
          />
        </el-select>
        <el-button type="primary" :loading="loading" @click="loadViewData">刷新数据</el-button>
        <el-button @click="router.push('/p-09')">指标对比下钻</el-button>
      </template>
    </PageHeader>

    <!-- ===================== 模式 A：多公司总览模式 ===================== -->
    <template v-if="isMultiMode">
      <div class="kpi-grid" v-loading="loading">
        <KpiCard
          label="合计营业收入"
          :value="ovRevParts.value"
          :unit="ovRevParts.unit"
          :badge="periodLabel"
          tone="primary"
          :hint="`覆盖 ${ovKpi?.company_count ?? ovCompanies.length} 家真实上市公司`"
        />
        <KpiCard
          label="合计归母净利润"
          :value="ovProfitParts.value"
          :unit="ovProfitParts.unit"
          :badge="periodLabel"
          :tone="(ovKpi?.total_parent_net_profit ?? 0) < 0 ? 'danger' : 'success'"
          :hint="`合计资产 ${formatWanToYi(ovKpi?.total_assets)}`"
        />
        <KpiCard
          label="平均毛利率 / ROE"
          :value="fmtNum(ovKpi?.avg_gross_margin)"
          :unit="ovKpi?.avg_gross_margin != null ? '%' : ''"
          badge="盈利均值"
          tone="success"
          :hint="`平均 ROE ${fmtPct(ovKpi?.avg_roe)} · 平均负债率 ${fmtPct(ovKpi?.avg_debt_ratio ?? ovKpi?.avg_debt_asset_ratio)}`"
        />
        <KpiCard
          label="跨公司活跃风险预警"
          :value="ovKpi?.active_alert_count ?? '—'"
          unit="条"
          :badge="(ovKpi?.active_alert_count ?? 0) > 0 ? '需关注' : '平稳'"
          :badge-type="(ovKpi?.active_alert_count ?? 0) > 0 ? 'danger' : 'success'"
          :tone="(ovKpi?.active_alert_count ?? 0) > 0 ? 'danger' : 'success'"
          :hint="`已勾稽报表 ${ovKpi?.reconciled_statement_count ?? '—'} 份 · 未读消息 ${overview?.unread_count ?? 0} 条`"
          clickable
          @click="router.push('/p-10')"
        />
      </div>

      <!-- 多公司多期趋势叠加折线图 -->
      <div class="surface-card">
        <div class="section-head">
          <div>
            <h2>多公司历年核心指标趋势叠加</h2>
            <span class="section-sub">覆盖 2022–2025 年报及最新季报走势，支持切换核心维度</span>
          </div>
          <el-radio-group v-model="trendMetric" size="small">
            <el-radio-button value="REV">营业收入(亿元)</el-radio-button>
            <el-radio-button value="PARENT_NET_PROFIT">归母净利润(亿元)</el-radio-button>
            <el-radio-button value="OCF">经营现金流(亿元)</el-radio-button>
            <el-radio-button value="GROSS_MARGIN">毛利率(%)</el-radio-button>
            <el-radio-button value="ROE">ROE(%)</el-radio-button>
            <el-radio-button value="DEBT_ASSET_RATIO">资产负债率(%)</el-radio-button>
          </el-radio-group>
        </div>
        <EChartBox :option="multiTrendOption" :height="320" />
      </div>

      <!-- 盈利-杠杆分布对比 & 核心排行榜 -->
      <div class="two-col-grid">
        <div class="surface-card">
          <div class="section-head">
            <div>
              <h2>盈利质量 vs 财务杠杆分布（{{ periodLabel }}）</h2>
              <span class="section-sub">X 轴：资产负债率(%) · Y 轴：ROE(%) · 气泡大小：营收规模</span>
            </div>
          </div>
          <EChartBox :option="profitLeverageOption" :height="300" />
        </div>

        <div class="surface-card">
          <div class="section-head">
            <div>
              <h2>多公司核心指标排行榜（{{ periodLabel }}）</h2>
              <span class="section-sub">点击任一公司立即切换至单公司聚焦模式</span>
            </div>
            <el-select v-model="rankKey" size="small" style="width: 140px">
              <el-option label="按营业收入" value="by_rev" />
              <el-option label="按归母净利润" value="by_profit" />
              <el-option label="按 ROE" value="by_roe" />
              <el-option label="按毛利率" value="by_gross_margin" />
              <el-option label="按经营现金流" value="by_ocf" />
            </el-select>
          </div>
          <el-table :data="activeRankings" size="small" max-height="295" @row-click="focusCompany" style="cursor: pointer">
            <el-table-column type="index" label="#" width="44" align="center" />
            <el-table-column label="上市公司" min-width="140">
              <template #default="{ row }">
                <strong>{{ row.short_name || row.company_name }}</strong>
                <div class="section-sub">{{ row.stock_code }}</div>
              </template>
            </el-table-column>
            <el-table-column prop="industry_name" label="行业" width="110" show-overflow-tooltip />
            <el-table-column label="指标值" width="135" align="right">
              <template #default="{ row }">
                <span class="tabular" style="font-weight: 700; color: var(--navy)">
                  {{ formatRankValue(row) }}
                </span>
              </template>
            </el-table-column>
          </el-table>
        </div>
      </div>

      <!-- 各公司财务与风险总览明细表 -->
      <div class="surface-card">
        <div class="section-head">
          <h2>多公司核心经营与风险评分总览（{{ periodLabel }}）</h2>
          <el-button link type="primary" @click="router.push('/p-12')">进入深度对标 →</el-button>
        </div>
        <el-table :data="ovCompanies" size="small">
          <el-table-column label="上市公司" min-width="165" fixed>
            <template #default="{ row }">
              <strong>{{ row.short_name || row.company_name }}</strong>
              <div class="section-sub">{{ row.stock_code }} · {{ row.industry_name || 'A股' }}</div>
            </template>
          </el-table-column>
          <el-table-column label="营业收入" width="125" align="right">
            <template #default="{ row }"><span class="tabular">{{ formatWanToYi(getMetric(row, 'REV')) }}</span></template>
          </el-table-column>
          <el-table-column label="归母净利润" width="125" align="right">
            <template #default="{ row }">
              <span class="tabular" :style="{ color: Number(getMetric(row, 'PARENT_NET_PROFIT')) < 0 ? 'var(--danger)' : 'var(--ink)' }">
                {{ formatWanToYi(getMetric(row, 'PARENT_NET_PROFIT')) }}
              </span>
            </template>
          </el-table-column>
          <el-table-column label="经营现金流" width="125" align="right">
            <template #default="{ row }"><span class="tabular">{{ formatWanToYi(getMetric(row, 'OCF')) }}</span></template>
          </el-table-column>
          <el-table-column label="毛利率" width="88" align="right">
            <template #default="{ row }"><span class="tabular">{{ fmtPct(getMetric(row, 'GROSS_MARGIN')) }}</span></template>
          </el-table-column>
          <el-table-column label="ROE" width="82" align="right">
            <template #default="{ row }"><span class="tabular">{{ fmtPct(getMetric(row, 'ROE')) }}</span></template>
          </el-table-column>
          <el-table-column label="负债率" width="88" align="right">
            <template #default="{ row }"><span class="tabular">{{ fmtPct(getMetric(row, 'DEBT_ASSET_RATIO')) }}</span></template>
          </el-table-column>
          <el-table-column label="风险评分 / 等级" width="135" align="center">
            <template #default="{ row }">
              <el-tag :type="riskLevelType(getRiskScore(row), getRiskLevel(row))" size="small" effect="light">
                {{ getRiskScore(row) ?? '—' }} · {{ getRiskLevel(row) || '—' }}
              </el-tag>
            </template>
          </el-table-column>
          <el-table-column label="活跃预警" width="85" align="center">
            <template #default="{ row }">
              <span class="tabular" :style="{ color: getAlertCount(row) > 0 ? 'var(--danger)' : 'var(--emerald)', fontWeight: 600 }">
                {{ getAlertCount(row) }}
              </span>
            </template>
          </el-table-column>
          <el-table-column label="下钻操作" width="145" fixed="right">
            <template #default="{ row }">
              <el-button size="small" link type="primary" @click="focusCompany(row)">聚焦公司</el-button>
              <el-button size="small" link type="success" @click="goCompanyStmt(row)">三大报表</el-button>
            </template>
          </el-table-column>
        </el-table>
      </div>

      <!-- 跨公司活跃风险预警 -->
      <div class="surface-card">
        <div class="section-head">
          <h2>跨公司活跃风险预警（{{ ovAlerts.length }} 条）</h2>
          <el-button link type="primary" @click="router.push('/p-10')">进入预警处置中心 →</el-button>
        </div>
        <el-table :data="ovAlerts" size="small">
          <el-table-column label="上市公司" width="150">
            <template #default="{ row }">
              <strong>{{ row.short_name || row.company_name || companyStore.getCompanyShortName(row.company_id) }}</strong>
              <div class="section-sub">{{ row.stock_code || '' }}</div>
            </template>
          </el-table-column>
          <el-table-column prop="alert_no" label="编号" width="120">
            <template #default="{ row }"><span class="mono-chip">{{ row.alert_no }}</span></template>
          </el-table-column>
          <el-table-column label="级别" width="80">
            <template #default="{ row }">
              <el-tag :type="ALERT_LEVEL_META[row.alert_level]?.type || 'info'" size="small">
                {{ ALERT_LEVEL_META[row.alert_level]?.label || row.alert_level }}
              </el-tag>
            </template>
          </el-table-column>
          <el-table-column prop="content" label="预警内容" min-width="240" />
          <el-table-column label="AI 归因分析" min-width="230">
            <template #default="{ row }">{{ formatAttribution(row.attribution) }}</template>
          </el-table-column>
        </el-table>
      </div>
    </template>

    <!-- ===================== 模式 B：单公司聚焦模式 ===================== -->
    <template v-else>
      <!-- 单公司档案条 -->
      <div v-if="currentCompanyInfo" class="company-banner">
        <div class="cb-left">
          <div class="cb-title-row">
            <strong>{{ currentCompanyInfo.company_name }}</strong>
            <span class="mono-chip">{{ currentCompanyInfo.stock_code }}</span>
            <el-tag size="small" effect="light">{{ formatExchange(currentCompanyInfo.exchange, currentCompanyInfo.stock_code) }}</el-tag>
            <el-tag v-if="currentCompanyInfo.industry_name" size="small" type="info" effect="plain">
              {{ currentCompanyInfo.industry_name }}
            </el-tag>
            <el-tag v-if="currentCompanyInfo.market_segment" size="small" type="success" effect="plain">
              {{ currentCompanyInfo.market_segment }}
            </el-tag>
          </div>
          <div class="cb-meta">
            <span>当前报告期：{{ formatPeriodLabel(singleDash?.period || companyStore.selectedPeriod) }}</span>
            <span>·</span>
            <span>公开数据来源：{{ singleDash?.source_name || currentCompanyInfo.source_name || '交易所公开财报' }}</span>
          </div>
        </div>
        <div class="cb-actions">
          <el-button size="small" @click="companyStore.setCompany(null)">返回多公司总览</el-button>
          <el-button size="small" type="primary" plain @click="router.push('/p-08')">查看三大报表明细</el-button>
        </div>
      </div>

      <div v-if="singleDash && singleDash.has_data === false" class="surface-card">
        <el-empty
          :description="`${activeCompanyName} 在 ${formatPeriodLabel(companyStore.selectedPeriod)} 暂无生效财务报表数据，请在顶部切换其他报告期`"
        />
      </div>

      <template v-else-if="singleDash">
        <div class="kpi-grid">
          <KpiCard
            label="营业收入"
            :value="singleRevParts.value"
            :unit="singleRevParts.unit"
            :badge="formatPeriodLabel(singleDash.period)"
            tone="primary"
            hint="合并利润表营业收入"
            clickable
            @click="router.push('/p-08')"
          />
          <KpiCard
            label="归母净利润"
            :value="singleProfitParts.value"
            :unit="singleProfitParts.unit"
            :badge="formatPeriodLabel(singleDash.period)"
            :tone="(singleStatementTotals.PARENT_NET_PROFIT ?? 0) < 0 ? 'danger' : 'success'"
            :hint="`资产总计 ${formatWanToYi(singleStatementTotals.ASSET_TOTAL)}`"
            clickable
            @click="router.push('/p-08')"
          />
          <KpiCard
            v-for="m in singleSummaryMetrics"
            :key="m.ind_code"
            :label="m.ind_name"
            :value="m.value === null || m.value === undefined ? '—' : Number(m.value).toFixed(2)"
            :unit="m.value === null || m.value === undefined ? '' : m.unit"
            :badge="formatPeriodLabel(singleDash.period)"
            :tone="(m.value ?? 0) < 0 ? 'danger' : 'primary'"
            :hint="`生效口径指标 · ${m.ind_code}`"
            clickable
            @click="router.push('/p-09')"
          />
          <KpiCard
            label="待处理风险预警"
            :value="singleAlerts.length"
            unit="条"
            :badge="singleAlerts.length > 0 ? '高优先级' : '平稳'"
            :badge-type="singleAlerts.length > 0 ? 'danger' : 'success'"
            :tone="singleAlerts.length > 0 ? 'danger' : 'success'"
            :hint="`站内未读通知 ${singleDash.unread_count ?? 0} 条`"
            clickable
            @click="router.push('/p-10')"
          />
        </div>

        <!-- 三大报表核心总额速览 -->
        <div class="surface-card compact">
          <div class="section-head" style="margin-bottom: 12px">
            <h2>三大法定报表核心总额（{{ formatPeriodLabel(singleDash.period) }}）</h2>
            <el-button link type="primary" @click="router.push('/p-08')">进入报表明细与溯源 →</el-button>
          </div>
          <div class="stmt-totals-grid">
            <div class="st-box">
              <span>资产总计</span>
              <strong class="tabular">{{ formatWanToYi(singleStatementTotals.ASSET_TOTAL) }}</strong>
            </div>
            <div class="st-box">
              <span>负债合计</span>
              <strong class="tabular">{{ formatWanToYi(singleStatementTotals.LIAB_TOTAL) }}</strong>
            </div>
            <div class="st-box">
              <span>所有者权益合计</span>
              <strong class="tabular">{{ formatWanToYi(singleStatementTotals.EQUITY_TOTAL) }}</strong>
            </div>
            <div class="st-box">
              <span>营业收入</span>
              <strong class="tabular">{{ formatWanToYi(singleStatementTotals.REV) }}</strong>
            </div>
            <div class="st-box">
              <span>归母净利润</span>
              <strong class="tabular">{{ formatWanToYi(singleStatementTotals.PARENT_NET_PROFIT) }}</strong>
            </div>
            <div class="st-box">
              <span>经营活动现金流净额</span>
              <strong class="tabular">{{ formatWanToYi(singleStatementTotals.OCF) }}</strong>
            </div>
          </div>
        </div>

        <div class="two-col-grid">
          <div class="surface-card">
            <div class="section-head">
              <h2>{{ activeCompanyName }} · 盈利能力历史趋势</h2>
              <span class="section-sub">单位：%</span>
            </div>
            <EChartBox :option="singleTrendOption" :height="280" />
          </div>

          <div class="surface-card">
            <div class="section-head">
              <h2>本期核心财务指标明细</h2>
              <el-button link type="primary" @click="router.push('/p-09')">查看全部指标 →</el-button>
            </div>
            <el-table :data="singleAllMetrics" size="small" max-height="280">
              <el-table-column prop="ind_name" label="指标名称" min-width="130" />
              <el-table-column label="本期数值" width="140" align="right">
                <template #default="{ row }">
                  <span
                    class="tabular"
                    :style="{ fontWeight: 600, color: (row.value ?? 0) < 0 ? 'var(--danger)' : 'var(--ink)' }"
                  >
                    {{ fmtVal(row.value, row.unit) }}
                  </span>
                </template>
              </el-table-column>
            </el-table>
          </div>
        </div>

        <div class="surface-card">
          <div class="section-head">
            <h2>{{ activeCompanyName }} · 活跃风险预警清单</h2>
            <el-button link type="primary" @click="router.push('/p-10')">进入处置闭环 →</el-button>
          </div>
          <el-table :data="singleAlerts" size="small">
            <el-table-column prop="alert_no" label="编号" width="120">
              <template #default="{ row }"><span class="mono-chip">{{ row.alert_no }}</span></template>
            </el-table-column>
            <el-table-column label="级别" width="85">
              <template #default="{ row }">
                <el-tag :type="ALERT_LEVEL_META[row.alert_level]?.type || 'info'" size="small">
                  {{ ALERT_LEVEL_META[row.alert_level]?.label || row.alert_level }}
                </el-tag>
              </template>
            </el-table-column>
            <el-table-column prop="content" label="预警内容" min-width="260" />
            <el-table-column label="AI 归因分析" min-width="240">
              <template #default="{ row }">{{ formatAttribution(row.attribution) }}</template>
            </el-table-column>
          </el-table>
        </div>
      </template>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import type { EChartsOption } from 'echarts';
import http, { unwrap } from '@/api/http';
import { useCompanyStore } from '@/stores/company';
import EChartBox from '@/components/EChartBox.vue';
import PageHeader from '@/components/PageHeader.vue';
import KpiCard from '@/components/KpiCard.vue';
import {
  ALERT_LEVEL_META,
  COMPANY_COLORS,
  fmtPct,
  fmtVal,
  formatAttribution,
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
const companyStore = useCompanyStore();

const loading = ref(false);
const overview = ref<Record<string, any> | null>(null);
const singleDash = ref<Record<string, any> | null>(null);
const trendMetric = ref<'REV' | 'PARENT_NET_PROFIT' | 'OCF' | 'GROSS_MARGIN' | 'ROE' | 'DEBT_ASSET_RATIO'>('REV');
const rankKey = ref<'by_rev' | 'by_profit' | 'by_roe' | 'by_gross_margin' | 'by_ocf'>('by_rev');

const isMultiMode = computed(() => companyStore.selectedCompanyId === null);
const currentCompanyInfo = computed(() => companyStore.effectiveCompany);
const activeCompanyName = computed(
  () => currentCompanyInfo.value?.short_name || currentCompanyInfo.value?.company_name || '上市公司'
);
const periodLabel = computed(() =>
  formatPeriodLabel(
    overview.value?.period || companyStore.selectedPeriod,
    overview.value?.report_type || companyStore.reportType
  )
);

// Overview computed
const ovKpi = computed(() => overview.value?.kpi_summary || null);
const ovCompanies = computed<Array<Record<string, any>>>(() =>
  Array.isArray(overview.value?.companies) ? overview.value!.companies : []
);
const ovAlerts = computed<Array<Record<string, any>>>(() =>
  Array.isArray(overview.value?.active_alerts) ? overview.value!.active_alerts : []
);
const ovRevParts = computed(() => formatWanToYiParts(ovKpi.value?.total_rev));
const ovProfitParts = computed(() => formatWanToYiParts(ovKpi.value?.total_parent_net_profit));

function fmtNum(val: unknown): string {
  if (val === null || val === undefined || val === '') return '—';
  const n = Number(val);
  return Number.isNaN(n) ? '—' : n.toFixed(2);
}

function getMetric(row: Record<string, any>, code: string): number | null {
  const m = row.metrics || row.summary_metrics || {};
  const st = row.statement_totals || {};
  if (m[code] !== undefined && m[code] !== null) return Number(m[code]);
  if (st[code] !== undefined && st[code] !== null) return Number(st[code]);
  return null;
}

function getAlertCount(row: Record<string, any>): number {
  return Number(row?.active_alert_count ?? row?.alert_count ?? 0) || 0;
}

function riskLevelType(score?: number | null, level?: string): 'success' | 'warning' | 'danger' | 'info' {
  if (level?.includes('高') || (score !== null && score !== undefined && score < 65)) return 'danger';
  if (level?.includes('中') || (score !== null && score !== undefined && score < 80)) return 'warning';
  return 'success';
}

const activeRankings = computed<Array<Record<string, any>>>(() => {
  const raw = overview.value?.rankings?.[rankKey.value];
  if (Array.isArray(raw) && raw.length > 0) return raw;
  // Fallback sorting from overview.companies
  const mapCode: Record<string, string> = {
    by_rev: 'REV',
    by_profit: 'PARENT_NET_PROFIT',
    by_roe: 'ROE',
    by_gross_margin: 'GROSS_MARGIN',
    by_ocf: 'OCF',
  };
  const code = mapCode[rankKey.value];
  return [...ovCompanies.value]
    .map((c) => ({ ...c, value: getMetric(c, code) }))
    .sort((a, b) => (b.value ?? -Infinity) - (a.value ?? -Infinity));
});

function formatRankValue(row: Record<string, any>): string {
  const isMoney = ['by_rev', 'by_profit', 'by_ocf'].includes(rankKey.value);
  const codeMap: Record<string, string> = {
    by_rev: 'REV',
    by_profit: 'PARENT_NET_PROFIT',
    by_roe: 'ROE',
    by_gross_margin: 'GROSS_MARGIN',
    by_ocf: 'OCF',
  };
  const val = row.value !== undefined ? row.value : getMetric(row, codeMap[rankKey.value]);
  return isMoney ? formatWanToYi(val) : fmtPct(val);
}

const multiTrendOption = computed<EChartsOption>(() => {
  const rawTrends = overview.value?.trends;
  const isMoney = ['REV', 'PARENT_NET_PROFIT', 'OCF'].includes(trendMetric.value);
  let xLabels: string[] = [];
  let series: Array<any> = [];

  if (rawTrends && !Array.isArray(rawTrends) && typeof rawTrends === 'object' && Array.isArray(rawTrends.series)) {
    // Canonical backend shape: { report_type, periods: string[], series: [{ company_id, short_name, stock_code, points: [{ period, REV, ... }] }] }
    const periods: string[] =
      Array.isArray(rawTrends.periods) && rawTrends.periods.length > 0
        ? [...rawTrends.periods]
        : Array.from(
            new Set<string>(
              rawTrends.series.flatMap((s: any) =>
                Array.isArray(s.points) ? s.points.map((pt: any) => String(pt.period)) : []
              )
            )
          ).sort();
    xLabels = periods.map((p) => formatPeriodLabel(p, rawTrends.report_type));
    series = rawTrends.series.map((s: any, idx: number) => {
      const pointMap = new Map<string, Record<string, any>>();
      if (Array.isArray(s.points)) {
        for (const pt of s.points) {
          if (pt && pt.period) pointMap.set(String(pt.period), pt);
        }
      }
      return {
        name: s.short_name || s.company_name || companyStore.getCompanyShortName(s.company_id),
        type: 'line' as const,
        smooth: true,
        symbolSize: 7,
        lineStyle: { width: 2.5 },
        itemStyle: { color: COMPANY_COLORS[idx % COMPANY_COLORS.length] },
        data: periods.map((p) => {
          const pt = pointMap.get(p);
          const raw = pt ? pt[trendMetric.value] : null;
          return isMoney ? wanToYiNumber(raw) : toSafeNumber(raw);
        }),
      };
    });
  } else if (Array.isArray(rawTrends)) {
    // Legacy array shape: [{ period, label?, series: [{ company_id, short_name, [metric]: val }] }]
    const trends = rawTrends as Array<{ period: string; label?: string; series?: Array<Record<string, any>> }>;
    xLabels = trends.map((t) => t.label || formatPeriodLabel(t.period));
    const compMap = new Map<number, string>();
    for (const c of ovCompanies.value) {
      compMap.set(c.company_id, c.short_name || c.company_name);
    }
    for (const t of trends) {
      for (const s of t.series || []) {
        if (!compMap.has(s.company_id)) {
          compMap.set(s.company_id, s.short_name || `公司#${s.company_id}`);
        }
      }
    }
    const companyEntries = Array.from(compMap.entries());
    series = companyEntries.map(([cid, name], idx) => ({
      name,
      type: 'line' as const,
      smooth: true,
      symbolSize: 7,
      lineStyle: { width: 2.5 },
      itemStyle: { color: COMPANY_COLORS[idx % COMPANY_COLORS.length] },
      data: trends.map((t) => {
        const hit = (t.series || []).find((s) => Number(s.company_id) === Number(cid));
        const raw = hit ? hit[trendMetric.value] : null;
        return isMoney ? wanToYiNumber(raw) : toSafeNumber(raw);
      }),
    }));
  }

  return {
    tooltip: {
      trigger: 'axis',
      valueFormatter: (val) =>
        val === null || val === undefined
          ? '—'
          : isMoney
          ? `${Number(val).toFixed(2)} 亿元`
          : `${Number(val).toFixed(2)}%`,
    },
    legend: { bottom: 2 },
    grid: { left: 58, right: 24, top: 24, bottom: 50 },
    xAxis: { type: 'category', data: xLabels },
    yAxis: {
      type: 'value',
      name: isMoney ? '亿元' : '%',
      axisLabel: { formatter: isMoney ? '{value}' : '{value}%' },
    },
    series,
  };
});

const profitLeverageOption = computed<EChartsOption>(() => {
  const pts = ovCompanies.value.map((c, idx) => {
    const debt = getMetric(c, 'DEBT_ASSET_RATIO');
    const roe = getMetric(c, 'ROE');
    const revYi = wanToYiNumber(getMetric(c, 'REV')) ?? 100;
    return {
      name: c.short_name || c.company_name,
      value: [debt, roe, revYi],
      itemStyle: { color: COMPANY_COLORS[idx % COMPANY_COLORS.length] },
    };
  });

  return {
    tooltip: {
      trigger: 'item',
      formatter: (params: any) => {
        const v = params.value || [];
        return `<strong>${params.name}</strong><br/>资产负债率：${v[0] ?? '—'}%<br/>ROE：${v[1] ?? '—'}%<br/>营业收入：${v[2] ?? '—'} 亿元`;
      },
    },
    grid: { left: 54, right: 28, top: 24, bottom: 42 },
    xAxis: { type: 'value', name: '资产负债率(%)', nameLocation: 'middle', nameGap: 26 },
    yAxis: { type: 'value', name: 'ROE(%)' },
    series: [
      {
        type: 'scatter',
        symbolSize: (val: number[]) => {
          const rev = Math.max(0, Number(val[2] || 0));
          return Math.min(54, Math.max(16, Math.sqrt(rev) * 0.55));
        },
        label: { show: true, position: 'top', formatter: '{b}', fontSize: 12, color: '#334155' },
        data: pts,
      },
    ],
  };
});

// Single-company computed
const singleAllMetrics = computed(() => (Array.isArray(singleDash.value?.metrics) ? singleDash.value!.metrics : []));
const singleAlerts = computed(() =>
  Array.isArray(singleDash.value?.active_alerts) ? singleDash.value!.active_alerts : []
);
const singleStatementTotals = computed<Record<string, number | null>>(() => {
  const st = singleDash.value?.statement_totals || {};
  const storeLatestPeriod =
    currentCompanyInfo.value?.latest_period || singleDash.value?.company?.latest_period;
  const allowStoreFallback = Boolean(
    singleDash.value?.period && storeLatestPeriod && singleDash.value.period === storeLatestPeriod
  );
  const fromStore = allowStoreFallback ? currentCompanyInfo.value?.summary_metrics || {} : {};
  return {
    ASSET_TOTAL: toSafeNumber(st.ASSET_TOTAL ?? fromStore.ASSET_TOTAL),
    LIAB_TOTAL: toSafeNumber(st.LIAB_TOTAL ?? fromStore.LIAB_TOTAL),
    EQUITY_TOTAL: toSafeNumber(st.EQUITY_TOTAL ?? fromStore.EQUITY_TOTAL),
    REV: toSafeNumber(st.REV ?? fromStore.REV),
    PARENT_NET_PROFIT: toSafeNumber(st.PARENT_NET_PROFIT ?? fromStore.PARENT_NET_PROFIT),
    OCF: toSafeNumber(st.OCF ?? fromStore.OCF),
  };
});
const singleRevParts = computed(() => formatWanToYiParts(singleStatementTotals.value.REV));
const singleProfitParts = computed(() => formatWanToYiParts(singleStatementTotals.value.PARENT_NET_PROFIT));

const singleSummaryMetrics = computed(() => {
  const list = singleAllMetrics.value;
  const preferred = ['GROSS_MARGIN', 'ROE', 'DEBT_ASSET_RATIO', 'CURRENT_RATIO', 'NET_MARGIN'];
  const picked = preferred.map((c) => list.find((m: any) => m.ind_code === c)).filter(Boolean);
  return (picked.length >= 3 ? picked : list).slice(0, 5);
});

const singleTrendOption = computed<EChartsOption>(() => {
  const trends: Array<{ period: string; metrics: Record<string, number | null> }> = Array.isArray(
    singleDash.value?.trends
  )
    ? singleDash.value!.trends
    : [];
  return {
    tooltip: {
      trigger: 'axis',
      valueFormatter: (val) => (val === null || val === undefined ? '—' : `${Number(val).toFixed(2)}%`),
    },
    legend: { bottom: 0, data: ['毛利率(%)', '净利率(%)', 'ROE(%)'] },
    grid: { left: 48, right: 20, top: 24, bottom: 40 },
    xAxis: { type: 'category', data: trends.map((t) => formatPeriodLabel(t.period)) },
    yAxis: { type: 'value', axisLabel: { formatter: '{value}%' } },
    series: [
      {
        name: '毛利率(%)',
        type: 'bar',
        barMaxWidth: 34,
        data: trends.map((t) => t.metrics?.GROSS_MARGIN ?? null),
        itemStyle: { color: '#14325C', borderRadius: [6, 6, 0, 0] },
      },
      {
        name: '净利率(%)',
        type: 'line',
        smooth: true,
        symbolSize: 8,
        data: trends.map((t) => t.metrics?.NET_MARGIN ?? null),
        itemStyle: { color: '#2563EB' },
      },
      {
        name: 'ROE(%)',
        type: 'line',
        smooth: true,
        symbolSize: 8,
        data: trends.map((t) => t.metrics?.ROE ?? null),
        itemStyle: { color: '#0F766E' },
      },
    ],
  };
});

function onModeSwitch(val: string | number) {
  if (val === 'multi') {
    companyStore.setCompany(null);
  } else {
    companyStore.setCompany(companyStore.effectiveCompanyId);
  }
}

function focusCompany(row: Record<string, any>) {
  companyStore.setCompany(row.company_id);
}

function goCompanyStmt(row: Record<string, any>) {
  companyStore.setCompany(row.company_id);
  router.push('/p-08');
}

async function loadViewData() {
  loading.value = true;
  try {
    await companyStore.ensureLoaded();
    if (isMultiMode.value) {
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
    } else {
      const data = await unwrap<Record<string, any>>(
        http.get('/dashboard', {
          params: {
            company_id: companyStore.effectiveCompanyId,
            period: companyStore.selectedPeriod,
          },
        })
      );
      singleDash.value = data;
      const periodsToSync =
        Array.isArray(data.all_available_periods) && data.all_available_periods.length > 0
          ? data.all_available_periods
          : data.available_periods;
      if (Array.isArray(periodsToSync) && periodsToSync.length > 0) {
        companyStore.syncPeriodsFromApi(periodsToSync);
      }
    }
  } finally {
    loading.value = false;
  }
}

watch(
  () => [companyStore.selectedCompanyId, companyStore.selectedPeriod, companyStore.reportType],
  () => {
    loadViewData();
  }
);

onMounted(loadViewData);
</script>

<style scoped>
.company-banner {
  background: linear-gradient(90deg, #F8FAFC 0%, #EFF6FF 100%);
  border: 1px solid #BFDBFE;
  border-radius: 12px;
  padding: 15px 18px;
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 12px;
}
.cb-title-row {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
  font-size: 16px;
  color: var(--ink);
}
.cb-meta {
  margin-top: 5px;
  font-size: 12.5px;
  color: var(--muted);
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.cb-actions {
  display: flex;
  gap: 8px;
}
.stmt-totals-grid {
  display: grid;
  grid-template-columns: repeat(6, minmax(0, 1fr));
  gap: 12px;
}
.st-box {
  background: #F8FAFC;
  border: 1px solid var(--line);
  border-radius: 9px;
  padding: 11px 13px;
}
.st-box span {
  display: block;
  font-size: 11.5px;
  color: var(--muted);
}
.st-box strong {
  display: block;
  margin-top: 4px;
  font-size: 14.5px;
  color: var(--navy);
}
@media (max-width: 1120px) {
  .stmt-totals-grid {
    grid-template-columns: repeat(3, minmax(0, 1fr));
  }
}
@media (max-width: 640px) {
  .stmt-totals-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
</style>
