<template>
  <div class="page-wrap">
    <PageHeader
      title="跨公司风险预警中心"
      subtitle="支持全部上市公司跨企业预警联防或单公司聚焦核查；透明拆解五维财务风险评分与处置闭环"
      code="P-10"
    >
      <template #actions>
        <el-select
          v-if="canViewAlerts"
          :model-value="scopeSelectValue"
          style="width: 215px"
          @change="onScopeChange"
        >
          <el-option label="全部上市公司预警" value="ALL" />
          <el-option
            v-for="c in companyStore.companies"
            :key="c.company_id"
            :label="`${c.short_name || c.company_name} (${c.stock_code})`"
            :value="c.company_id"
          />
        </el-select>
        <el-button v-if="canEvaluate" type="warning" plain :loading="scanning" @click="evaluateAlerts">
          {{ isAllCompanies ? '一键扫描全部公司' : '运行该公司实时检测' }}
        </el-button>
        <el-button v-if="canEditRule" type="primary" @click="ruleDialog = true">新增预警规则</el-button>
      </template>
    </PageHeader>

    <!-- 多公司/单公司五维风险评分拆解区 -->
    <div v-if="canViewAlerts" class="surface-card compact">
      <div class="section-head" style="margin-bottom: 12px">
        <div>
          <h2>
            五维财务风险评分拆解 · {{ companyStore.getCompanyLabel(scoreCompanyId) }}（{{ companyStore.currentPeriodLabel }}）
          </h2>
          <span class="section-sub">权重合计 100%，仅作内控与财务分析提示</span>
        </div>
        <div v-if="isAllCompanies && companyStore.companies.length > 0" class="score-switcher">
          <button
            v-for="c in companyStore.companies"
            :key="c.company_id"
            type="button"
            class="score-pill"
            :class="{ active: scoreCompanyId === c.company_id }"
            @click="switchScoreCompany(c.company_id)"
          >
            {{ c.short_name || c.company_name }}
          </button>
        </div>
      </div>

      <div v-if="riskScore" class="score-layout">
        <KpiCard
          :label="`${companyStore.getCompanyShortName(scoreCompanyId)} 风险综合评分`"
          :value="riskScore.total_score !== null && riskScore.total_score !== undefined ? Number(riskScore.total_score).toFixed(2) : '—'"
          unit="/ 100"
          :badge="riskScore.risk_level || '暂无评分'"
          :badge-type="(riskScore.total_score ?? 100) < 70 ? 'danger' : (riskScore.total_score ?? 100) < 82 ? 'warning' : 'success'"
          :tone="(riskScore.total_score ?? 100) < 70 ? 'danger' : (riskScore.total_score ?? 100) < 82 ? 'warning' : 'success'"
          :hint="riskScore.formula_trace || '五大维度加权计算'"
        />
        <div class="dim-bars-box">
          <div class="dim-bars">
            <div v-for="d in scoreDimensions" :key="d.key" class="dim-row">
              <div class="dim-meta">
                <strong>{{ d.label }}</strong>
                <span class="tabular">得分 {{ d.scoreText }} · 权重 {{ Math.round(d.weight * 100) }}%</span>
              </div>
              <el-progress
                :percentage="Math.min(100, Math.max(0, Number(d.score)))"
                :stroke-width="8"
                :color="d.score < 70 ? '#DC2626' : '#14325C'"
                :show-text="false"
              />
            </div>
          </div>
        </div>
      </div>
      <el-empty v-else :image-size="54" description="当前报告期暂无该公司的风险评分数据" />
    </div>

    <div class="surface-card">
      <el-tabs v-model="activeTab" class="clean-tabs">
        <el-tab-pane v-if="canViewAlerts" :label="`预警处置列表 (${alertTotal})`" name="alerts">
          <div class="toolbar-row">
            <div class="toolbar-group">
              <el-select v-model="filterStatus" clearable placeholder="处置状态" size="small" style="width: 130px" @change="onFilterChange">
                <el-option label="待处理" :value="0" />
                <el-option label="处理中" :value="1" />
                <el-option label="已闭环" :value="2" />
              </el-select>
              <el-select v-model="filterLevel" clearable placeholder="预警级别" size="small" style="width: 130px" @change="onFilterChange">
                <el-option label="严重" :value="3" />
                <el-option label="重要" :value="2" />
                <el-option label="提示" :value="1" />
              </el-select>
            </div>
            <el-button size="small" @click="loadAll">刷新</el-button>
          </div>

          <el-table :data="alerts" v-loading="loading">
            <el-table-column label="上市公司" width="160" fixed>
              <template #default="{ row }">
                <div style="font-weight: 600">
                  {{ row.short_name || row.company_name || companyStore.getCompanyShortName(row.company_id) }}
                </div>
                <div class="section-sub">{{ row.stock_code || '' }}</div>
              </template>
            </el-table-column>
            <el-table-column prop="alert_no" label="编号" width="120">
              <template #default="{ row }"><span class="mono-chip">{{ row.alert_no }}</span></template>
            </el-table-column>
            <el-table-column label="报告期" width="105">
              <template #default="{ row }">{{ formatPeriodLabel(row.period) }}</template>
            </el-table-column>
            <el-table-column label="级别" width="80">
              <template #default="{ row }">
                <el-tag :type="ALERT_LEVEL_META[row.alert_level]?.type || 'info'" size="small">
                  {{ ALERT_LEVEL_META[row.alert_level]?.label || row.alert_level }}
                </el-tag>
              </template>
            </el-table-column>
            <el-table-column label="预警内容与 AI 归因" min-width="300">
              <template #default="{ row }">
                <div style="font-weight: 600">{{ row.content }}</div>
                <div class="section-sub" style="margin-top: 3px">{{ formatAttribution(row.attribution) }}</div>
              </template>
            </el-table-column>
            <el-table-column prop="trigger_count" label="触发次数" width="85" align="center" />
            <el-table-column label="处置状态" width="95">
              <template #default="{ row }">
                <el-tag :type="ALERT_STATUS_META[row.status]?.type || 'info'" size="small" effect="light">
                  {{ ALERT_STATUS_META[row.status]?.label || row.status }}
                </el-tag>
              </template>
            </el-table-column>
            <el-table-column label="操作" width="195" fixed="right">
              <template #default="{ row }">
                <el-button v-if="isCfo && row.status !== 2" size="small" link type="primary" @click="assignAlert(row)">指派</el-button>
                <el-button v-if="canEvaluate && row.status !== 2" size="small" link type="success" @click="closeAlert(row)">闭环关闭</el-button>
                <el-button size="small" link @click="openTimeline(row)">时间线</el-button>
              </template>
            </el-table-column>
          </el-table>

          <div style="display: flex; justify-content: flex-end; margin-top: 14px">
            <el-pagination
              v-model:current-page="alertPage"
              v-model:page-size="alertPageSize"
              :total="alertTotal"
              :page-sizes="[10, 20, 50]"
              layout="total, sizes, prev, pager, next"
              size="small"
              @current-change="loadAlerts"
              @size-change="onFilterChange"
            />
          </div>
        </el-tab-pane>

        <el-tab-pane :label="`预警规则库 (${rules.length})`" name="rules">
          <el-table :data="rules" size="small">
            <el-table-column prop="rule_code" label="规则编码" width="135">
              <template #default="{ row }"><span class="mono-chip">{{ row.rule_code }}</span></template>
            </el-table-column>
            <el-table-column prop="rule_name" label="规则名称" width="200" />
            <el-table-column prop="condition_expr" label="触发条件" min-width="220" />
            <el-table-column prop="rule_source" label="内控/披露依据" width="190" />
          </el-table>
        </el-tab-pane>
      </el-tabs>
    </div>

    <el-drawer v-model="timelineDrawer" :title="`预警处置时间线 · ${timelineAlert?.alert_no || ''}`" size="440px">
      <el-timeline v-if="timelineEvents.length">
        <el-timeline-item v-for="e in timelineEvents" :key="e.event_id" :timestamp="e.created_at" placement="top">
          <strong>{{ e.action }}</strong>
          <div class="section-sub" style="margin-top: 4px">{{ e.note || '无附加说明' }}</div>
        </el-timeline-item>
      </el-timeline>
      <el-empty v-else description="暂无处置时间线记录" />
    </el-drawer>

    <el-dialog v-model="ruleDialog" title="新增风险预警规则" width="500px">
      <el-form label-width="100px">
        <el-form-item label="规则编码" required><el-input v-model="ruleForm.rule_code" placeholder="如 RULE-DAR-01" /></el-form-item>
        <el-form-item label="规则名称" required><el-input v-model="ruleForm.rule_name" /></el-form-item>
        <el-form-item label="关联指标"><el-input v-model="ruleForm.ind_code" placeholder="如 DEBT_ASSET_RATIO" /></el-form-item>
        <el-form-item label="条件表达式" required>
          <el-input v-model="ruleForm.condition_expr" placeholder="如 DEBT_ASSET_RATIO > 70 或 value < 1.2" />
          <div class="section-sub" style="margin-top: 4px">支持指标编码或内置变量（value / mom / yoy / OCF / consecutive / gap_count）</div>
        </el-form-item>
        <el-form-item label="预警级别">
          <el-select v-model="ruleForm.alert_level" style="width: 100%">
            <el-option label="提示" :value="1" />
            <el-option label="重要" :value="2" />
            <el-option label="严重" :value="3" />
          </el-select>
        </el-form-item>
        <el-form-item label="规则依据"><el-input v-model="ruleForm.rule_source" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="ruleDialog = false">取消</el-button>
        <el-button type="primary" @click="saveRule">保存规则</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { ElMessage, ElMessageBox } from 'element-plus';
import http, { unwrap, type PageResult } from '@/api/http';
import { useAuthStore } from '@/stores/auth';
import { useCompanyStore } from '@/stores/company';
import PageHeader from '@/components/PageHeader.vue';
import KpiCard from '@/components/KpiCard.vue';
import {
  ALERT_LEVEL_META,
  ALERT_STATUS_META,
  IND_CATEGORY_LABELS,
  formatAttribution,
  formatPeriodLabel,
} from '@/utils/format';

const auth = useAuthStore();
const companyStore = useCompanyStore();
const canViewAlerts = computed(() => auth.hasRole('cfo', 'analyst', 'auditor'));
const canEvaluate = computed(() => auth.hasRole('cfo', 'analyst'));
const canEditRule = computed(() => auth.hasRole('cfo', 'admin'));
const isCfo = computed(() => auth.hasRole('cfo'));

const loading = ref(false);
const scanning = ref(false);
const activeTab = ref(canViewAlerts.value ? 'alerts' : 'rules');
const alerts = ref<Array<Record<string, any>>>([]);
const alertTotal = ref(0);
const alertPage = ref(1);
const alertPageSize = ref(20);
const filterStatus = ref<number | undefined>(undefined);
const filterLevel = ref<number | undefined>(undefined);
const rules = ref<Array<Record<string, any>>>([]);
const riskScore = ref<Record<string, any> | null>(null);
const scoreCompanyId = ref<number>(1);
const ruleDialog = ref(false);
const timelineDrawer = ref(false);
const timelineAlert = ref<Record<string, any> | null>(null);

const isAllCompanies = computed(() => companyStore.selectedCompanyId === null);
const scopeSelectValue = computed<string | number>(() =>
  companyStore.selectedCompanyId === null ? 'ALL' : companyStore.selectedCompanyId
);

const ruleForm = reactive({
  rule_code: '',
  rule_name: '',
  rule_category: 'indicator',
  ind_code: 'DEBT_ASSET_RATIO',
  condition_expr: 'DEBT_ASSET_RATIO > 70',
  alert_level: 2,
  owner_id: 1,
  rule_source: '上市公司财务风控内控规范',
});

const timelineEvents = computed(() => timelineAlert.value?.timeline || timelineAlert.value?.events || []);

const scoreDimensions = computed(() => {
  const detail = riskScore.value?.dimension_detail;
  if (!detail || typeof detail !== 'object') return [];
  return Object.entries(detail).map(([key, val]: [string, any]) => {
    const raw = val?.score;
    const numeric = raw !== null && raw !== undefined ? Number(raw) : 0;
    return {
      key,
      label: IND_CATEGORY_LABELS[key] || key,
      score: Number.isFinite(numeric) ? Number(numeric.toFixed(2)) : 0,
      scoreText: raw !== null && raw !== undefined && Number.isFinite(numeric) ? numeric.toFixed(2) : '—',
      weight: val?.weight ?? 0,
    };
  });
});

function onScopeChange(val: string | number) {
  if (val === 'ALL') {
    companyStore.setCompany(null);
  } else {
    companyStore.setCompany(Number(val));
  }
}

async function switchScoreCompany(cid: number) {
  scoreCompanyId.value = cid;
  await loadRiskScore();
}

async function loadRiskScore() {
  if (!canViewAlerts.value) return;
  try {
    riskScore.value = await unwrap<Record<string, any>>(
      http.get('/risk-scores', {
        params: { company_id: scoreCompanyId.value, period: companyStore.selectedPeriod },
      })
    );
  } catch {
    riskScore.value = null;
  }
}

async function loadAlerts() {
  if (!canViewAlerts.value) return;
  const a = await unwrap<PageResult<Record<string, any>>>(
    http.get('/alerts', {
      params: {
        company_id: companyStore.selectedCompanyId ?? undefined,
        period: companyStore.selectedPeriod,
        status: filterStatus.value,
        alert_level: filterLevel.value,
        page: alertPage.value,
        page_size: alertPageSize.value,
      },
    })
  );
  alerts.value = a.items;
  alertTotal.value = a.total;
}

async function loadAll() {
  loading.value = true;
  try {
    await companyStore.ensureLoaded();
    scoreCompanyId.value = companyStore.selectedCompanyId ?? companyStore.effectiveCompanyId;

    const tasks: Array<Promise<unknown>> = [
      unwrap<Array<Record<string, any>>>(http.get('/alert-rules')).then((r) => {
        rules.value = r;
      }),
    ];
    if (canViewAlerts.value) {
      tasks.push(loadAlerts());
      tasks.push(loadRiskScore());
    }
    await Promise.all(tasks);
  } finally {
    loading.value = false;
  }
}

function onFilterChange() {
  alertPage.value = 1;
  loadAlerts();
}

async function evaluateAlerts() {
  scanning.value = true;
  try {
    if (isAllCompanies.value) {
      const res = await unwrap<{ triggered_count: number; evaluated_companies?: number[] }>(
        http.post('/alerts/evaluate', { period: companyStore.selectedPeriod })
      );
      const count = res.evaluated_companies?.length ?? companyStore.companies.length;
      ElMessage.success(
        `风险扫描完成（覆盖 ${count} 家上市公司）：共命中/合并 ${res.triggered_count || 0} 条预警`
      );
    } else {
      const res = await unwrap<{ triggered_count: number }>(
        http.post('/alerts/evaluate', {
          company_id: companyStore.effectiveCompanyId,
          period: companyStore.selectedPeriod,
        })
      );
      ElMessage.success(
        `风险扫描完成（${companyStore.getCompanyShortName(companyStore.effectiveCompanyId)}）：共命中/合并 ${res.triggered_count || 0} 条预警`
      );
    }
    await loadAll();
  } finally {
    scanning.value = false;
  }
}

async function assignAlert(row: Record<string, any>) {
  const { value } = await ElMessageBox.prompt('填写指派跟进说明（默认指派给分析师 analyst01）：', '指派责任人', {
    inputValue: '请核查该上市公司对应财务科目变动与公告披露解释',
  });
  await unwrap(http.post(`/alerts/${row.alert_id}/assign`, { owner_id: 1, note: value }));
  ElMessage.success('预警已指派并写入处置时间线');
  await loadAll();
}

async function closeAlert(row: Record<string, any>) {
  const { value } = await ElMessageBox.prompt('关闭预警必须填写处置闭环说明：', '闭环关闭预警');
  await unwrap(http.post(`/alerts/${row.alert_id}/close`, { handle_note: value }));
  ElMessage.success('预警已闭环关闭');
  await loadAll();
}

function openTimeline(row: Record<string, any>) {
  timelineAlert.value = row;
  timelineDrawer.value = true;
}

async function saveRule() {
  await unwrap(http.post('/alert-rules', ruleForm));
  ElMessage.success('规则已保存');
  ruleDialog.value = false;
  await loadAll();
}

watch(
  () => [companyStore.selectedCompanyId, companyStore.selectedPeriod],
  () => {
    alertPage.value = 1;
    loadAll();
  }
);

onMounted(loadAll);
</script>

<style scoped>
.score-switcher {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.score-pill {
  border: 1px solid var(--line);
  background: #F8FAFC;
  color: var(--ink-secondary);
  font-size: 12px;
  padding: 4px 10px;
  border-radius: 999px;
  cursor: pointer;
  transition: all 0.15s;
}
.score-pill:hover {
  border-color: var(--accent);
}
.score-pill.active {
  background: var(--navy);
  border-color: var(--navy);
  color: #FFFFFF;
  font-weight: 600;
}
.score-layout {
  display: grid;
  grid-template-columns: 300px 1fr;
  gap: 16px;
}
.dim-bars-box {
  background: #F8FAFC;
  border: 1px solid var(--line);
  border-radius: 10px;
  padding: 14px 16px;
}
.dim-bars {
  display: flex;
  flex-direction: column;
  gap: 11px;
}
.dim-meta {
  display: flex;
  justify-content: space-between;
  font-size: 13px;
  margin-bottom: 4px;
}
@media (max-width: 900px) {
  .score-layout {
    grid-template-columns: 1fr;
  }
}
</style>
