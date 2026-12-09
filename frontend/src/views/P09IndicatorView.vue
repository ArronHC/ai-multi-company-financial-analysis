<template>
  <div class="page-wrap">
    <PageHeader
      title="多公司指标横向对比与指标库"
      subtitle="跨上市公司多期核心指标矩阵横向对比、趋势走势可视化与单公司生效口径公式管理；空值严格显示“—”"
      code="P-09"
    >
      <template #actions>
        <el-button v-if="canRun && activeTab === 'single'" type="primary" @click="recalculate">触发口径重算</el-button>
        <el-button v-if="canEditDef" @click="defDialog = true">新增指标公式</el-button>
      </template>
    </PageHeader>

    <div class="surface-card">
      <el-tabs v-model="activeTab" class="clean-tabs">
        <!-- ===================== Tab 1: 多公司横向对比 ===================== -->
        <el-tab-pane label="多公司横向对比" name="compare">
          <div class="toolbar-row">
            <div class="toolbar-group">
              <el-select
                v-model="selectedCompIds"
                multiple
                collapse-tags
                collapse-tags-tooltip
                placeholder="选择对比公司"
                style="width: 310px"
                @change="loadComparison"
              >
                <el-option
                  v-for="c in companyStore.companies"
                  :key="c.company_id"
                  :label="`${c.short_name || c.company_name} (${c.stock_code})`"
                  :value="c.company_id"
                />
              </el-select>

              <el-select
                v-model="selectedPeriods"
                multiple
                collapse-tags
                collapse-tags-tooltip
                placeholder="选择对比报告期"
                style="width: 260px"
                @change="loadComparison"
              >
                <el-option
                  v-for="p in companyStore.availablePeriods"
                  :key="p.period"
                  :label="`${p.label} (${p.period})`"
                  :value="p.period"
                />
              </el-select>

              <el-radio-group v-model="compareCategory" size="small">
                <el-radio-button value="">全部维度</el-radio-button>
                <el-radio-button value="profitability">盈利</el-radio-button>
                <el-radio-button value="solvency">偿债</el-radio-button>
                <el-radio-button value="cashflow">现金流</el-radio-button>
                <el-radio-button value="operation">营运</el-radio-button>
                <el-radio-button value="growth">成长</el-radio-button>
              </el-radio-group>
            </div>

            <el-button size="small" type="primary" :loading="cmpLoading" @click="loadComparison">刷新对比</el-button>
          </div>

          <!-- 横向对比矩阵表 -->
          <div class="section-head" style="margin-top: 8px; margin-bottom: 10px">
            <h2>
              多公司指标横向对比矩阵
              <span class="section-sub" style="margin-left: 8px">
                基准期：{{ formatPeriodLabel(comparison?.latest_period || selectedPeriods[selectedPeriods.length - 1]) }}
              </span>
            </h2>
          </div>

          <el-table :data="matrixRows" v-loading="cmpLoading" size="small" border>
            <el-table-column label="指标名称" min-width="160" fixed>
              <template #default="{ row }">
                <div style="font-weight: 600">{{ row.ind_name }}</div>
                <div class="section-sub">
                  {{ IND_CATEGORY_LABELS[row.ind_category] || row.ind_category }} · {{ row.unit || '—' }}
                </div>
              </template>
            </el-table-column>
            <el-table-column
              v-for="comp in comparedCompanies"
              :key="comp.company_id"
              :label="`${comp.short_name || comp.company_name} (${comp.stock_code})`"
              min-width="145"
              align="right"
            >
              <template #default="{ row }">
                <span
                  class="tabular"
                  :style="{
                    fontWeight: 700,
                    color: cellColor(row.values[comp.company_id], row.bestVal, row.ind_code),
                  }"
                >
                  {{ fmtVal(row.values[comp.company_id], row.unit) }}
                </span>
              </template>
            </el-table-column>
          </el-table>

          <!-- ECharts 分组柱状图 & 多期趋势折线图 -->
          <div class="two-col-grid" style="margin-top: 20px">
            <div class="chart-panel">
              <div class="section-head" style="margin-bottom: 10px">
                <h2>
                  核心百分比指标分组对比（{{ formatPeriodLabel(comparison?.latest_period) }}）
                </h2>
                <span class="section-sub">单位：%</span>
              </div>
              <EChartBox :option="compareBarOption" :height="300" />
            </div>

            <div class="chart-panel">
              <div class="section-head" style="margin-bottom: 10px">
                <h2>多期趋势走势对比</h2>
                <el-select v-model="selectedTrendInd" size="small" style="width: 160px">
                  <el-option
                    v-for="ind in trendIndOptions"
                    :key="ind.ind_code"
                    :label="`${ind.ind_name} (${ind.unit || ''})`"
                    :value="ind.ind_code"
                  />
                </el-select>
              </div>
              <EChartBox :option="compareTrendOption" :height="300" />
            </div>
          </div>
        </el-tab-pane>

        <!-- ===================== Tab 2: 单公司指标详情与公式管理 ===================== -->
        <el-tab-pane label="单公司指标详情与公式库" name="single">
          <div v-if="blockedReason" class="notice-bar danger" style="margin-bottom: 14px">
            <span><strong>计算阻断提示：</strong>{{ blockedReason }}</span>
          </div>

          <div class="toolbar-row">
            <div class="toolbar-group">
              <el-select
                :model-value="companyStore.effectiveCompanyId"
                size="small"
                style="width: 200px"
                @change="(val: number) => companyStore.setCompany(val)"
              >
                <el-option
                  v-for="c in companyStore.companies"
                  :key="c.company_id"
                  :label="`${c.short_name || c.company_name} (${c.stock_code})`"
                  :value="c.company_id"
                />
              </el-select>
              <el-radio-group v-model="category" size="small" @change="loadSingleAll">
                <el-radio-button value="">全部维度</el-radio-button>
                <el-radio-button value="solvency">偿债能力</el-radio-button>
                <el-radio-button value="profitability">盈利能力</el-radio-button>
                <el-radio-button value="operation">营运能力</el-radio-button>
                <el-radio-button value="cashflow">现金流</el-radio-button>
                <el-radio-button value="growth">成长能力</el-radio-button>
              </el-radio-group>
            </div>
            <el-segmented
              v-model="viewMode"
              size="small"
              :options="[
                { label: '指标明细表', value: 'table' },
                { label: '指标对标图', value: 'chart' },
                { label: `公式定义库 (${definitions.length})`, value: 'defs' },
              ]"
            />
          </div>

          <el-table v-if="viewMode === 'table'" :data="indicators" v-loading="loading">
            <el-table-column prop="ind_name" label="指标名称" width="155">
              <template #default="{ row }">
                <div style="font-weight: 600">{{ row.ind_name }}</div>
                <div class="section-sub">{{ IND_CATEGORY_LABELS[row.ind_category] || row.ind_category }}</div>
              </template>
            </el-table-column>
            <el-table-column label="本期计算值" width="145" align="right">
              <template #default="{ row }">
                <span
                  class="tabular"
                  :style="{ fontSize: '15px', fontWeight: 700, color: (row.value ?? 0) < 0 ? 'var(--danger)' : 'var(--navy)' }"
                >
                  {{ fmtVal(row.value, row.unit) }}
                </span>
              </template>
            </el-table-column>
            <el-table-column label="同比" width="105" align="right">
              <template #default="{ row }">
                <span class="tabular" :style="{ color: Number(row.compare_yoy) < 0 ? 'var(--danger)' : 'var(--emerald)' }">
                  {{ fmtSigned(row.compare_yoy) }}
                </span>
              </template>
            </el-table-column>
            <el-table-column label="环比" width="105" align="right">
              <template #default="{ row }">
                <span class="tabular" :style="{ color: Number(row.compare_mom) < 0 ? 'var(--danger)' : 'var(--emerald)' }">
                  {{ fmtSigned(row.compare_mom) }}
                </span>
              </template>
            </el-table-column>
            <el-table-column label="行业参考值" width="120" align="right">
              <template #default="{ row }">
                <span class="tabular">{{ fmtVal(row.benchmark, row.unit) }}</span>
              </template>
            </el-table-column>
            <el-table-column prop="formula" label="计算过程与取数明细" min-width="230">
              <template #default="{ row }">
                <span class="mono-chip">{{ row.formula || '—' }}</span>
              </template>
            </el-table-column>
          </el-table>

          <div v-else-if="viewMode === 'chart'" style="padding-top: 8px">
            <EChartBox :option="singleChartOption" :height="340" />
          </div>

          <el-table v-else :data="definitions" v-loading="loading" size="small">
            <el-table-column prop="ind_code" label="指标编码" width="160">
              <template #default="{ row }"><span class="mono-chip">{{ row.ind_code }}</span></template>
            </el-table-column>
            <el-table-column prop="ind_name" label="指标名称" width="150" />
            <el-table-column label="能力维度" width="110">
              <template #default="{ row }">
                <el-tag size="small" effect="plain">{{ IND_CATEGORY_LABELS[row.ind_category] || row.ind_category }}</el-tag>
              </template>
            </el-table-column>
            <el-table-column prop="formula_expr" label="公式表达式" min-width="220">
              <template #default="{ row }"><span class="mono-chip">{{ row.formula_expr }}</span></template>
            </el-table-column>
            <el-table-column prop="formula_desc" label="口径说明" min-width="180" show-overflow-tooltip />
            <el-table-column prop="unit" label="单位" width="75" align="center" />
            <el-table-column label="对外可见" width="95" align="center">
              <template #default="{ row }">
                <el-tag :type="row.is_external_visible ? 'success' : 'info'" size="small">
                  {{ row.is_external_visible ? '公开/IR' : '仅内部' }}
                </el-tag>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>
      </el-tabs>
    </div>

    <el-dialog v-model="defDialog" title="新增财务指标公式定义" width="480px">
      <el-form label-width="100px">
        <el-form-item label="指标编码" required><el-input v-model="defForm.ind_code" placeholder="如 ROA" /></el-form-item>
        <el-form-item label="指标名称" required><el-input v-model="defForm.ind_name" /></el-form-item>
        <el-form-item label="能力维度">
          <el-select v-model="defForm.ind_category" style="width: 100%">
            <el-option v-for="(label, key) in IND_CATEGORY_LABELS" :key="key" :label="label" :value="key" />
          </el-select>
        </el-form-item>
        <el-form-item label="公式表达式" required><el-input v-model="defForm.formula_expr" /></el-form-item>
        <el-form-item label="公式说明"><el-input v-model="defForm.formula_desc" /></el-form-item>
        <el-form-item label="计量单位"><el-input v-model="defForm.unit" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="defDialog = false">取消</el-button>
        <el-button type="primary" @click="saveDef">校验并保存</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { ElMessage } from 'element-plus';
import type { EChartsOption } from 'echarts';
import http, { unwrap } from '@/api/http';
import { useAuthStore } from '@/stores/auth';
import { useCompanyStore } from '@/stores/company';
import EChartBox from '@/components/EChartBox.vue';
import PageHeader from '@/components/PageHeader.vue';
import {
  COMPANY_COLORS,
  IND_CATEGORY_LABELS,
  fmtSigned,
  fmtVal,
  formatPeriodLabel,
  getMatrixVal,
  toSafeNumber,
} from '@/utils/format';

const auth = useAuthStore();
const companyStore = useCompanyStore();
const canRun = computed(() => auth.hasRole('analyst', 'cfo'));
const canEditDef = computed(() => auth.hasRole('analyst', 'admin'));

const activeTab = ref<'compare' | 'single'>('compare');
const cmpLoading = ref(false);
const loading = ref(false);

// Multi-company comparison state
const selectedCompIds = ref<number[]>([]);
const selectedPeriods = ref<string[]>([]);
const compareCategory = ref('');
const comparison = ref<Record<string, any> | null>(null);
const selectedTrendInd = ref('GROSS_MARGIN');

// Single-company state
const category = ref('');
const viewMode = ref('table');
const indicators = ref<Array<Record<string, any>>>([]);
const definitions = ref<Array<Record<string, any>>>([]);
const blockedReason = ref('');
const defDialog = ref(false);

const defForm = reactive({
  ind_code: '',
  ind_name: '',
  ind_category: 'profitability',
  formula_expr: 'NET_PROFIT / ASSET_TOTAL * 100',
  formula_desc: '净利润 / 资产总计',
  unit: '%',
  is_external_visible: 1,
});

const comparedCompanies = computed<Array<Record<string, any>>>(() => {
  if (Array.isArray(comparison.value?.companies) && comparison.value!.companies.length > 0) {
    return comparison.value!.companies;
  }
  return companyStore.companies.filter((c) => selectedCompIds.value.includes(c.company_id));
});

const indicatorDefs = computed<Array<Record<string, any>>>(() => {
  const defs = Array.isArray(comparison.value?.indicator_defs) ? comparison.value!.indicator_defs : [];
  if (!compareCategory.value) return defs;
  return defs.filter((d: any) => d.ind_category === compareCategory.value);
});

/**
 * Normalize indicator_matrix from API (supports by_company map, array values, and object-keyed formats).
 */
const matrixRows = computed(() => {
  const rawMatrix = comparison.value?.indicator_matrix;
  const defs = indicatorDefs.value;

  // Format A: array of { ind_code, ind_name, ind_category, unit, by_company: { [cid]: { value } }, values: [...] }
  if (Array.isArray(rawMatrix)) {
    return rawMatrix
      .filter((r: any) => !compareCategory.value || r.ind_category === compareCategory.value)
      .map((r: any) => {
        const vals: Record<number, number | null> = {};
        for (const c of comparedCompanies.value) {
          const cid = c.company_id;
          vals[cid] = getMatrixVal(r, cid);
        }
        const nums = Object.values(vals).filter((v): v is number => v !== null && Number.isFinite(v));
        const bestVal = nums.length ? (r.ind_code === 'DEBT_ASSET_RATIO' ? Math.min(...nums) : Math.max(...nums)) : null;
        return {
          ind_code: r.ind_code,
          ind_name: r.ind_name,
          ind_category: r.ind_category,
          unit: r.unit,
          values: vals,
          bestVal,
        };
      });
  }

  // Format B: object keyed by company_id -> { [ind_code]: val } or ind_code -> { [company_id]: val }
  if (rawMatrix && typeof rawMatrix === 'object') {
    return defs.map((d: any) => {
      const vals: Record<number, number | null> = {};
      for (const c of comparedCompanies.value) {
        const cid = c.company_id;
        const byInd = rawMatrix[d.ind_code]?.[cid] ?? rawMatrix[d.ind_code]?.[String(cid)];
        const byComp = rawMatrix[cid]?.[d.ind_code] ?? rawMatrix[String(cid)]?.[d.ind_code];
        const raw = byInd !== undefined ? byInd : byComp;
        vals[cid] = toSafeNumber(typeof raw === 'object' && raw !== null ? raw.value : raw);
      }
      const nums = Object.values(vals).filter((v): v is number => v !== null && Number.isFinite(v));
      const bestVal = nums.length ? (d.ind_code === 'DEBT_ASSET_RATIO' ? Math.min(...nums) : Math.max(...nums)) : null;
      return {
        ind_code: d.ind_code,
        ind_name: d.ind_name,
        ind_category: d.ind_category,
        unit: d.unit,
        values: vals,
        bestVal,
      };
    });
  }
  return [];
});

function cellColor(val: number | null, bestVal: number | null, indCode: string): string {
  if (val === null || val === undefined) return 'var(--muted)';
  if (val < 0) return 'var(--danger)';
  if (bestVal !== null && val === bestVal && indCode !== 'DEBT_ASSET_RATIO') return 'var(--emerald)';
  return 'var(--ink)';
}

const compareBarOption = computed<EChartsOption>(() => {
  const pctRows = matrixRows.value.filter((r) => r.unit === '%').slice(0, 6);
  const categories = pctRows.map((r) => r.ind_name);
  const series = comparedCompanies.value.map((c, idx) => ({
    name: c.short_name || c.company_name,
    type: 'bar' as const,
    barMaxWidth: 22,
    itemStyle: { color: COMPANY_COLORS[idx % COMPANY_COLORS.length], borderRadius: [4, 4, 0, 0] },
    data: pctRows.map((r) => r.values[c.company_id] ?? null),
  }));

  return {
    tooltip: {
      trigger: 'axis',
      axisPointer: { type: 'shadow' },
      valueFormatter: (val) => (val === null || val === undefined ? '—' : `${Number(val).toFixed(2)}%`),
    },
    legend: { top: 0, type: 'scroll' },
    grid: { left: 48, right: 16, top: 38, bottom: 28 },
    xAxis: { type: 'category', data: categories, axisLabel: { interval: 0, fontSize: 11 } },
    yAxis: { type: 'value', axisLabel: { formatter: '{value}%' } },
    series,
  };
});

const trendIndOptions = computed(() => {
  const defs = Array.isArray(comparison.value?.indicator_defs) ? comparison.value!.indicator_defs : [];
  return defs.length
    ? defs
    : [
        { ind_code: 'GROSS_MARGIN', ind_name: '毛利率', unit: '%' },
        { ind_code: 'ROE', ind_name: '净资产收益率(ROE)', unit: '%' },
        { ind_code: 'NET_MARGIN', ind_name: '净利率', unit: '%' },
        { ind_code: 'DEBT_ASSET_RATIO', ind_name: '资产负债率', unit: '%' },
      ];
});

const compareTrendOption = computed<EChartsOption>(() => {
  const rawTrends = comparison.value?.trend_series;
  const byInd =
    rawTrends && typeof rawTrends === 'object' && !Array.isArray(rawTrends)
      ? rawTrends[selectedTrendInd.value]
      : null;

  const srcPeriods: string[] =
    Array.isArray(byInd?.periods) && byInd.periods.length > 0
      ? [...byInd.periods]
      : Array.isArray(comparison.value?.periods) && comparison.value!.periods.length > 0
      ? [...comparison.value!.periods]
      : [...selectedPeriods.value];
  const periods: string[] = [...srcPeriods].sort();

  const indMeta = trendIndOptions.value.find((d: any) => d.ind_code === selectedTrendInd.value);
  const unit = byInd?.unit || indMeta?.unit || '';

  const series = comparedCompanies.value.map((c, idx) => {
    const cid = c.company_id;
    let dataPoints: Array<number | null> = periods.map(() => null);

    if (byInd && typeof byInd === 'object' && !Array.isArray(byInd) && Array.isArray(byInd.series)) {
      // Canonical backend shape: { ind_code, ind_name, unit, periods, series: [{ company_id, short_name, values: [...] }] }
      const hit = byInd.series.find((x: any) => Number(x.company_id) === Number(cid));
      if (hit) {
        const indPeriods: string[] = Array.isArray(byInd.periods) ? byInd.periods : srcPeriods;
        dataPoints = periods.map((p, i) => {
          if (Array.isArray(hit.values)) {
            const pIdx = indPeriods.indexOf(p);
            const v = pIdx >= 0 ? hit.values[pIdx] : hit.values[i];
            return toSafeNumber(v);
          }
          if (hit.values && typeof hit.values === 'object') {
            return toSafeNumber(hit.values[p]);
          }
          if (Array.isArray(hit.data)) {
            const pIdx = indPeriods.indexOf(p);
            return toSafeNumber(pIdx >= 0 ? hit.data[pIdx] : hit.data[i]);
          }
          return null;
        });
      }
    } else if (Array.isArray(byInd)) {
      // Legacy shape 1a: { [ind_code]: [{ company_id, values: { [period]: val } | number[] }] }
      const hit = byInd.find((x: any) => Number(x.company_id) === Number(cid));
      if (hit) {
        dataPoints = periods.map((p, i) => {
          const v = Array.isArray(hit.values) ? hit.values[i] : hit.values?.[p] ?? hit.data?.[i];
          return toSafeNumber(v);
        });
      }
    } else if (byInd && typeof byInd === 'object') {
      // Legacy shape 1b: { [ind_code]: { [cid]: { [period]: val } | number[] } }
      const compSeries = byInd[cid] ?? byInd[String(cid)];
      if (compSeries) {
        dataPoints = periods.map((p, i) => {
          const v = Array.isArray(compSeries) ? compSeries[i] : compSeries[p];
          return toSafeNumber(v);
        });
      }
    } else if (Array.isArray(rawTrends)) {
      // Legacy shape 2: [{ period, series: [{ company_id, [ind_code]: val }] }]
      dataPoints = periods.map((p) => {
        const pObj = rawTrends.find((x: any) => x.period === p);
        const hit = pObj?.series?.find((s: any) => Number(s.company_id) === Number(cid));
        const v = hit?.[selectedTrendInd.value] ?? hit?.metrics?.[selectedTrendInd.value];
        return toSafeNumber(v);
      });
    }

    return {
      name: c.short_name || c.company_name,
      type: 'line' as const,
      smooth: true,
      symbolSize: 7,
      itemStyle: { color: COMPANY_COLORS[idx % COMPANY_COLORS.length] },
      data: dataPoints,
    };
  });

  return {
    tooltip: {
      trigger: 'axis',
      valueFormatter: (val) => (val === null || val === undefined ? '—' : `${Number(val).toFixed(2)}${unit}`),
    },
    legend: { top: 0, type: 'scroll' },
    grid: { left: 50, right: 16, top: 38, bottom: 28 },
    xAxis: { type: 'category', data: periods.map((p) => formatPeriodLabel(p)) },
    yAxis: { type: 'value', axisLabel: { formatter: unit ? `{value}${unit}` : '{value}' } },
    series,
  };
});

// Single-company chart
const singleChartOption = computed<EChartsOption>(() => {
  const compName = companyStore.getCompanyShortName(companyStore.effectiveCompanyId);
  const valid = indicators.value.filter((i) => typeof i.value === 'number' && i.unit === '%');
  return {
    tooltip: { trigger: 'axis' },
    legend: { bottom: 0, data: [compName, '行业参考值'] },
    grid: { left: 50, right: 24, top: 24, bottom: 44 },
    xAxis: { type: 'category', data: valid.map((i) => i.ind_name) },
    yAxis: { type: 'value', axisLabel: { formatter: '{value}%' } },
    series: [
      {
        name: compName,
        type: 'bar',
        barMaxWidth: 36,
        data: valid.map((i) => i.value),
        itemStyle: { color: '#14325C', borderRadius: [5, 5, 0, 0] },
      },
      {
        name: '行业参考值',
        type: 'bar',
        barMaxWidth: 36,
        data: valid.map((i) => i.benchmark ?? null),
        itemStyle: { color: '#3B82F6', borderRadius: [5, 5, 0, 0] },
      },
    ],
  };
});

async function loadComparison() {
  if (selectedCompIds.value.length === 0) return;
  cmpLoading.value = true;
  try {
    const periodsStr = selectedPeriods.value.length
      ? [...selectedPeriods.value].sort().join(',')
      : companyStore.selectedPeriod;
    comparison.value = await unwrap<Record<string, any>>(
      http.get('/comparisons', {
        params: {
          company_ids: selectedCompIds.value.join(','),
          periods: periodsStr,
          stmt_type: 2,
        },
      })
    );
    const defs = comparison.value?.indicator_defs || [];
    if (defs.length && !defs.some((d: any) => d.ind_code === selectedTrendInd.value)) {
      selectedTrendInd.value = defs[0].ind_code;
    }
  } finally {
    cmpLoading.value = false;
  }
}

async function loadSingleIndicators() {
  const res = await unwrap<{ blocked_reason?: string; items: Array<Record<string, any>> }>(
    http.get('/indicators', {
      params: {
        company_id: companyStore.effectiveCompanyId,
        period: companyStore.selectedPeriod,
        category: category.value || undefined,
      },
    })
  );
  indicators.value = res.items;
  blockedReason.value = res.blocked_reason || '';
}

async function loadDefinitions() {
  definitions.value = await unwrap<Array<Record<string, any>>>(
    http.get('/indicator-definitions', { params: { category: category.value || undefined } })
  );
}

async function loadSingleAll() {
  loading.value = true;
  try {
    await Promise.all([loadSingleIndicators(), loadDefinitions()]);
  } finally {
    loading.value = false;
  }
}

async function recalculate() {
  const res = await unwrap<{ count: number }>(
    http.post('/indicator-runs', {
      company_id: companyStore.effectiveCompanyId,
      period: companyStore.selectedPeriod,
    })
  );
  ElMessage.success(`重算完成，已刷新 ${res.count} 项指标`);
  await Promise.all([loadSingleAll(), loadComparison()]);
}

async function saveDef() {
  await unwrap(http.post('/indicator-definitions', defForm));
  ElMessage.success('指标公式已保存');
  defDialog.value = false;
  await loadSingleAll();
}

watch(
  () => [companyStore.selectedCompanyId, companyStore.selectedPeriod],
  () => {
    loadSingleAll();
  }
);

onMounted(async () => {
  await companyStore.ensureLoaded();
  selectedCompIds.value = companyStore.allCompanyIds.slice(0, 6);
  const fyList = companyStore.fyPeriods.map((p) => p.period).slice(0, 3).sort();
  selectedPeriods.value = fyList.length ? fyList : [companyStore.selectedPeriod];
  await Promise.all([loadComparison(), loadSingleAll()]);
});
</script>

<style scoped>
.chart-panel {
  border: 1px solid var(--line);
  border-radius: 10px;
  padding: 14px 16px;
  background: #FFFFFF;
}
</style>
