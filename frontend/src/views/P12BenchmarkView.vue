<template>
  <div class="page-wrap">
    <PageHeader
      title="多公司深度对标与披露核查"
      subtitle="基于真实上市公司池开展多维能力雷达图、分组指标及三大报表科目横向对标，并核查监管披露完整性缺口"
      code="P-12"
    >
      <template #actions>
        <el-button @click="loadAll">刷新对标</el-button>
        <el-button v-if="canAddCompany" type="success" plain @click="companyDialog = true">新增上市公司入池</el-button>
        <el-button v-if="canAddPeer" type="primary" @click="peerDialog = true">新增扩展观察企业</el-button>
      </template>
    </PageHeader>

    <div class="surface-card">
      <el-tabs v-model="activeTab" class="clean-tabs">
        <!-- Tab 1: 多公司多维深度对标 -->
        <el-tab-pane v-if="canViewBenchmark" label="多公司深度对标与三大报表对比" name="benchmark">
          <div class="toolbar-row">
            <div class="toolbar-group">
              <el-select
                v-model="selectedCompIds"
                multiple
                collapse-tags
                collapse-tags-tooltip
                placeholder="选择对标上市公司"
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
              <el-radio-group v-model="stmtType" size="small" @change="loadComparison">
                <el-radio-button :value="2">利润表科目</el-radio-button>
                <el-radio-button :value="1">资产负债表科目</el-radio-button>
                <el-radio-button :value="3">现金流量表科目</el-radio-button>
              </el-radio-group>
            </div>
            <span class="section-sub">基准报告期：{{ companyStore.currentPeriodLabel }}</span>
          </div>

          <div class="two-col-grid" style="margin-bottom: 18px">
            <div class="chart-card">
              <div class="section-head" style="margin-bottom: 8px">
                <h2>多公司财务能力雷达对标</h2>
                <span class="section-sub">盈利 / 偿债 / 成长综合剖面</span>
              </div>
              <EChartBox :option="radarOption" :height="300" />
            </div>
            <div class="chart-card">
              <div class="section-head" style="margin-bottom: 8px">
                <h2>核心盈利与杠杆指标柱状对标</h2>
                <span class="section-sub">单位：%</span>
              </div>
              <EChartBox :option="barOption" :height="300" />
            </div>
          </div>

          <!-- 三大报表科目横向对比表 -->
          <div class="section-head" style="margin-bottom: 10px">
            <h2>{{ STMT_TYPE_LABELS[stmtType] }}核心科目横向对比（{{ companyStore.currentPeriodLabel }}）</h2>
            <span class="section-sub">自动换算亿元 / 万元，缺失项严格显示“—”</span>
          </div>
          <el-table :data="statementRows" v-loading="loading" size="small" border>
            <el-table-column prop="account_name" label="标准报表科目" min-width="180" fixed>
              <template #default="{ row }">
                <div style="font-weight: 600">{{ row.account_name }}</div>
                <div class="section-sub">{{ row.std_code || row.account_code || '' }}</div>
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
                    fontWeight: 600,
                    color: Number(row.values[comp.company_id]) < 0 ? 'var(--danger)' : 'var(--ink)',
                  }"
                >
                  {{ formatWanToYi(row.values[comp.company_id]) }}
                </span>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>

        <!-- Tab 2: 监管披露缺口核查 -->
        <el-tab-pane v-if="canViewDisclosure" :label="`监管披露缺口核查 (${disclosures.length})`" name="disclosure">
          <div class="toolbar-row">
            <div class="toolbar-group">
              <el-select
                :model-value="companyStore.effectiveCompanyId"
                size="small"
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
              <span class="section-sub">
                对照上市公司信息披露规范自动核查 {{ companyStore.getCompanyShortName(companyStore.effectiveCompanyId) }}（{{ companyStore.currentPeriodLabel }}）核心指标完整性
              </span>
            </div>
            <el-button v-if="canRunDisclosure" size="small" type="warning" plain @click="runDisclosure">
              重新核查披露缺口
            </el-button>
          </div>
          <el-table :data="disclosures" size="small">
            <el-table-column prop="item_code" label="检查项" width="125">
              <template #default="{ row }"><span class="mono-chip">{{ row.item_code }}</span></template>
            </el-table-column>
            <el-table-column prop="item_name" label="披露要求" width="210" />
            <el-table-column label="完整状态" width="110">
              <template #default="{ row }">
                <el-tag :type="GAP_LEVEL_META[row.gap_level]?.type || 'info'" size="small">
                  {{ GAP_LEVEL_META[row.gap_level]?.label || row.gap_level }}
                </el-tag>
              </template>
            </el-table-column>
            <el-table-column prop="evidence" label="核查依据与缺口说明" min-width="280" />
          </el-table>
        </el-tab-pane>

        <!-- Tab 3: 扩展观察企业与标杆库 -->
        <el-tab-pane :label="`扩展观察企业库 (${peers.length})`" name="peers">
          <div class="notice-bar" style="margin-bottom: 14px">
            <span>管理总览池以外的同业扩展观察企业及外部估值参考；CFO 审核通过后可用于扩展行业对标分析。</span>
          </div>
          <el-table :data="peers" size="small">
            <el-table-column prop="company_code" label="证券/企业代码" width="130">
              <template #default="{ row }"><span class="mono-chip">{{ row.company_code }}</span></template>
            </el-table-column>
            <el-table-column prop="company_name" label="企业名称" min-width="180" />
            <el-table-column label="行业分类" width="145">
              <template #default="{ row }">{{ industryLabel(row.industry_code) }}</template>
            </el-table-column>
            <el-table-column prop="valuation_pe" label="市盈率 PE" width="105" align="right" />
            <el-table-column prop="valuation_pb" label="市净率 PB" width="105" align="right" />
            <el-table-column prop="valuation_date" label="估值基准日" width="120" />
            <el-table-column prop="source" label="数据来源" width="130" />
            <el-table-column label="审核状态" width="105">
              <template #default="{ row }">
                <el-tag :type="row.audit_status === 1 ? 'success' : 'warning'" size="small" effect="light">
                  {{ row.audit_status === 1 ? '已审核' : '待审核' }}
                </el-tag>
              </template>
            </el-table-column>
            <el-table-column v-if="isCfo" label="操作" width="110" fixed="right">
              <template #default="{ row }">
                <el-button v-if="row.audit_status === 0" size="small" link type="primary" @click="approvePeer(row)">审核通过</el-button>
                <span v-else class="section-sub">已入池</span>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>
      </el-tabs>
    </div>

    <!-- 新增真实上市公司到总览池 -->
    <el-dialog v-model="companyDialog" title="新增真实上市公司到总览池" width="490px">
      <el-form label-width="105px">
        <el-form-item label="股票代码" required><el-input v-model="newCompanyForm.stock_code" placeholder="如 600036.SH 或 000858.SZ" /></el-form-item>
        <el-form-item label="公司全称" required><el-input v-model="newCompanyForm.company_name" placeholder="如 招商银行股份有限公司" /></el-form-item>
        <el-form-item label="证券简称" required><el-input v-model="newCompanyForm.short_name" placeholder="如 招商银行" /></el-form-item>
        <el-form-item label="交易所">
          <el-select v-model="newCompanyForm.exchange" style="width: 100%">
            <el-option label="上交所 (SH)" value="SH" />
            <el-option label="深交所 (SZ)" value="SZ" />
            <el-option label="北交所 (BJ)" value="BJ" />
          </el-select>
        </el-form-item>
        <el-form-item label="所属行业">
          <el-select v-model="newCompanyForm.industry_code" style="width: 100%" placeholder="选择行业分类" @change="onNewCompanyIndustryChange">
            <el-option
              v-for="ind in industryOptions"
              :key="ind.item_code"
              :label="`${ind.item_name} (${ind.item_code})`"
              :value="ind.item_code"
            />
          </el-select>
        </el-form-item>
        <el-form-item label="上市板块"><el-input v-model="newCompanyForm.market_segment" placeholder="如 主板 / 创业板 / 科创板" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="companyDialog = false">取消</el-button>
        <el-button type="primary" @click="createWatchlistCompany">加入总览池</el-button>
      </template>
    </el-dialog>

    <!-- 新增扩展观察企业 -->
    <el-dialog v-model="peerDialog" title="新增扩展观察企业（默认待审核）" width="460px">
      <el-form label-width="100px">
        <el-form-item label="证券/企业代码" required><el-input v-model="peerForm.company_code" placeholder="如 000651.SZ" /></el-form-item>
        <el-form-item label="企业名称" required><el-input v-model="peerForm.company_name" placeholder="如 格力电器" /></el-form-item>
        <el-form-item label="行业编码" required>
          <el-select v-model="peerForm.industry_code" style="width: 100%" placeholder="选择行业编码">
            <el-option
              v-for="ind in industryOptions"
              :key="ind.item_code"
              :label="`${ind.item_name} (${ind.item_code})`"
              :value="ind.item_code"
            />
          </el-select>
        </el-form-item>
        <el-form-item label="毛利率(%)"><el-input-number v-model="peerForm.gross_margin" :step="0.5" /></el-form-item>
        <el-form-item label="流动比率"><el-input-number v-model="peerForm.current_ratio" :step="0.1" /></el-form-item>
        <el-form-item label="PE / PB">
          <div style="display: flex; gap: 8px">
            <el-input-number v-model="peerForm.valuation_pe" :step="0.5" />
            <el-input-number v-model="peerForm.valuation_pb" :step="0.1" />
          </div>
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="peerDialog = false">取消</el-button>
        <el-button type="primary" @click="createPeer">保存（待审核）</el-button>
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
  GAP_LEVEL_META,
  STMT_TYPE_LABELS,
  formatWanToYi,
  getMatrixVal,
  toSafeNumber,
} from '@/utils/format';

const auth = useAuthStore();
const companyStore = useCompanyStore();
const isCfo = computed(() => auth.hasRole('cfo'));
const canAddCompany = computed(() => auth.hasRole('admin', 'cfo', 'analyst'));
const canAddPeer = computed(() => auth.hasRole('ir', 'analyst', 'admin', 'cfo'));
const canViewBenchmark = computed(() => auth.hasRole('ir', 'cfo', 'analyst', 'auditor'));
const canViewDisclosure = computed(() => auth.hasRole('ir', 'cfo', 'auditor'));
const canRunDisclosure = computed(() => auth.hasRole('ir', 'cfo'));

const DEFAULT_INDUSTRIES = [
  { item_code: 'POWER_EQUIP', item_name: '电力设备与新能源' },
  { item_code: 'AUTO', item_name: '汽车整车与零部件' },
  { item_code: 'FOOD_BEV', item_name: '食品饮料' },
  { item_code: 'HOME_APPLIANCE', item_name: '家用电器' },
  { item_code: 'SOLAR_PV', item_name: '光伏设备' },
];

const loading = ref(false);
const activeTab = ref(auth.hasRole('ir', 'cfo', 'analyst', 'auditor') ? 'benchmark' : 'peers');
const selectedCompIds = ref<number[]>([]);
const stmtType = ref<number>(2);
const comparison = ref<Record<string, any> | null>(null);
const peers = ref<Array<Record<string, any>>>([]);
const disclosures = ref<Array<Record<string, any>>>([]);
const industryOptions = ref<Array<{ item_code: string; item_name: string }>>([...DEFAULT_INDUSTRIES]);
const peerDialog = ref(false);
const companyDialog = ref(false);

const peerForm = reactive({
  company_code: '',
  company_name: '',
  industry_code: 'POWER_EQUIP',
  gross_margin: 25.0,
  current_ratio: 1.5,
  valuation_pe: 16.0,
  valuation_pb: 2.0,
  source: '公开年报摘录',
});

const newCompanyForm = reactive({
  stock_code: '',
  company_name: '',
  short_name: '',
  exchange: 'SH',
  industry_code: 'POWER_EQUIP',
  industry_name: '',
  market_segment: '主板',
  is_watchlist: 1,
});

function industryLabel(code?: string): string {
  if (!code) return '—';
  const hit = industryOptions.value.find((i) => i.item_code === code);
  return hit ? `${hit.item_name} (${hit.item_code})` : code;
}

function onNewCompanyIndustryChange(code: string) {
  const hit = industryOptions.value.find((i) => i.item_code === code);
  if (hit) newCompanyForm.industry_name = hit.item_name;
}

const comparedCompanies = computed<Array<Record<string, any>>>(() => {
  if (Array.isArray(comparison.value?.companies) && comparison.value!.companies.length > 0) {
    return comparison.value!.companies;
  }
  return companyStore.companies.filter((c) => selectedCompIds.value.includes(c.company_id));
});

function getIndicatorVal(indCode: string, companyId: number): number | null {
  const raw = comparison.value?.indicator_matrix;
  if (Array.isArray(raw)) {
    const row = raw.find((r: any) => r.ind_code === indCode);
    return getMatrixVal(row, companyId);
  }
  if (raw && typeof raw === 'object') {
    const byInd = raw[indCode]?.[companyId] ?? raw[indCode]?.[String(companyId)];
    const byComp = raw[companyId]?.[indCode] ?? raw[String(companyId)]?.[indCode];
    const v = byInd !== undefined ? byInd : byComp;
    return toSafeNumber(typeof v === 'object' && v !== null ? v.value : v);
  }
  return null;
}

const radarOption = computed<EChartsOption>(() => {
  const dims = [
    { code: 'GROSS_MARGIN', name: '毛利率(%)', max: 100 },
    { code: 'NET_MARGIN', name: '净利率(%)', max: 60 },
    { code: 'ROE', name: 'ROE(%)', max: 45 },
    { code: 'CURRENT_RATIO', name: '流动比率', max: 5 },
    { code: 'RND_RATIO', name: '研发费用率(%)', max: 15 },
  ];
  return {
    tooltip: {},
    legend: { bottom: 0 },
    radar: {
      radius: '62%',
      indicator: dims.map((d) => ({ name: d.name, max: d.max })),
    },
    series: [
      {
        type: 'radar',
        data: comparedCompanies.value.map((c, idx) => ({
          name: c.short_name || c.company_name,
          value: dims.map((d) => {
            const v = getIndicatorVal(d.code, c.company_id);
            if (v === null) return 0;
            return Math.min(d.max, Math.max(0, v));
          }),
          itemStyle: { color: COMPANY_COLORS[idx % COMPANY_COLORS.length] },
          areaStyle: { opacity: 0.08 },
        })),
      },
    ],
  };
});

const barOption = computed<EChartsOption>(() => {
  const keys = [
    { code: 'GROSS_MARGIN', label: '毛利率' },
    { code: 'NET_MARGIN', label: '净利率' },
    { code: 'ROE', label: 'ROE' },
    { code: 'DEBT_ASSET_RATIO', label: '资产负债率' },
  ];
  return {
    tooltip: {
      trigger: 'axis',
      axisPointer: { type: 'shadow' },
      valueFormatter: (val) => (val === null || val === undefined ? '—' : `${Number(val).toFixed(2)}%`),
    },
    legend: { bottom: 0 },
    grid: { left: 48, right: 16, top: 18, bottom: 46 },
    xAxis: { type: 'category', data: keys.map((k) => k.label) },
    yAxis: { type: 'value', axisLabel: { formatter: '{value}%' } },
    series: comparedCompanies.value.map((c, idx) => ({
      name: c.short_name || c.company_name,
      type: 'bar',
      barMaxWidth: 22,
      itemStyle: { color: COMPANY_COLORS[idx % COMPANY_COLORS.length], borderRadius: [4, 4, 0, 0] },
      data: keys.map((k) => getIndicatorVal(k.code, c.company_id)),
    })),
  };
});

const statementRows = computed(() => {
  const raw = comparison.value?.statement_comparison;
  const rows = Array.isArray(raw) ? raw : Array.isArray(raw?.rows) ? raw.rows : [];
  return rows.map((r: any) => {
    const vals: Record<number, number | null> = {};
    for (const c of comparedCompanies.value) {
      const cid = c.company_id;
      const v = r.values?.[String(cid)] ?? r.values?.[cid] ?? r.company_values?.[String(cid)] ?? r.company_values?.[cid] ?? null;
      vals[cid] = toSafeNumber(v);
    }
    return {
      account_code: r.account_code,
      std_code: r.std_code,
      account_name: r.account_name,
      values: vals,
    };
  });
});

async function loadComparison() {
  if (!canViewBenchmark.value || selectedCompIds.value.length === 0) return;
  loading.value = true;
  try {
    comparison.value = await unwrap<Record<string, any>>(
      http.get('/comparisons', {
        params: {
          company_ids: selectedCompIds.value.join(','),
          periods: companyStore.selectedPeriod,
          stmt_type: stmtType.value,
        },
      })
    );
  } finally {
    loading.value = false;
  }
}

async function loadIndustries() {
  try {
    const list = await unwrap<Array<{ item_code: string; item_name: string }>>(
      http.get('/dictionaries', { params: { dict_type: 'industry', only_active: true } })
    );
    if (Array.isArray(list) && list.length > 0) {
      industryOptions.value = list;
      if (!list.some((i) => i.item_code === peerForm.industry_code)) {
        peerForm.industry_code = list.some((i) => i.item_code === 'POWER_EQUIP')
          ? 'POWER_EQUIP'
          : list[0].item_code;
      }
      if (!list.some((i) => i.item_code === newCompanyForm.industry_code)) {
        newCompanyForm.industry_code = list.some((i) => i.item_code === 'POWER_EQUIP')
          ? 'POWER_EQUIP'
          : list[0].item_code;
      }
      onNewCompanyIndustryChange(newCompanyForm.industry_code);
    }
  } catch {
    // Keep fallback industry options when unauthenticated or dictionary unavailable
  }
}

async function loadAll() {
  await companyStore.ensureLoaded();
  if (selectedCompIds.value.length === 0) {
    selectedCompIds.value = companyStore.allCompanyIds.slice(0, 6);
  }
  const tasks: Array<Promise<unknown>> = [
    loadIndustries(),
    unwrap<Array<Record<string, any>>>(http.get('/peers')).then((p) => {
      peers.value = p;
    }),
  ];
  if (canViewBenchmark.value) {
    tasks.push(loadComparison());
  }
  if (canViewDisclosure.value) {
    tasks.push(
      unwrap<{ items: Array<Record<string, any>> }>(
        http.get('/disclosure-checks', {
          params: { company_id: companyStore.effectiveCompanyId, period: companyStore.selectedPeriod },
        })
      ).then((d) => {
        disclosures.value = d.items || [];
      })
    );
  }
  await Promise.all(tasks);
}

async function createWatchlistCompany() {
  if (!newCompanyForm.stock_code.trim() || !newCompanyForm.company_name.trim()) {
    return ElMessage.warning('请填写股票代码和公司全称');
  }
  await unwrap(
    http.post('/companies', {
      company_code: newCompanyForm.stock_code.trim(),
      stock_code: newCompanyForm.stock_code.trim(),
      company_name: newCompanyForm.company_name.trim(),
      short_name: newCompanyForm.short_name.trim() || newCompanyForm.company_name.trim(),
      exchange: newCompanyForm.exchange,
      industry_code: newCompanyForm.industry_code || 'POWER_EQUIP',
      industry_name:
        newCompanyForm.industry_name.trim() ||
        industryOptions.value.find((i) => i.item_code === newCompanyForm.industry_code)?.item_name ||
        '综合行业',
      market_segment: newCompanyForm.market_segment.trim() || '主板',
      is_watchlist: 1,
    })
  );
  ElMessage.success('已新增上市公司到多公司总览池');
  companyDialog.value = false;
  await companyStore.loadCompanies(true);
  selectedCompIds.value = companyStore.allCompanyIds.slice(0, 6);
  await loadAll();
}

async function createPeer() {
  await unwrap(
    http.post('/peers', {
      company_code: peerForm.company_code,
      company_name: peerForm.company_name,
      industry_code: peerForm.industry_code,
      fin_summary: { gross_margin: peerForm.gross_margin, current_ratio: peerForm.current_ratio, roe: null },
      valuation_pe: peerForm.valuation_pe,
      valuation_pb: peerForm.valuation_pb,
      source: peerForm.source,
    })
  );
  ElMessage.success('已新增扩展观察企业（待审核）');
  peerDialog.value = false;
  await loadAll();
}

async function approvePeer(row: Record<string, any>) {
  await unwrap(http.post(`/peers/${row.peer_id}/approve`, { approved: true }));
  ElMessage.success('已审核通过并纳入扩展观察池');
  await loadAll();
}

async function runDisclosure() {
  await unwrap(
    http.post('/disclosure-checks/run', {
      company_id: companyStore.effectiveCompanyId,
      period: companyStore.selectedPeriod,
    })
  );
  ElMessage.success('披露完整性核查完成');
  await loadAll();
}

watch(
  () => [companyStore.selectedCompanyId, companyStore.selectedPeriod],
  () => {
    loadAll();
  }
);

onMounted(loadAll);
</script>

<style scoped>
.chart-card {
  border: 1px solid var(--line);
  border-radius: 10px;
  padding: 14px 16px;
  background: #FFFFFF;
}
</style>
