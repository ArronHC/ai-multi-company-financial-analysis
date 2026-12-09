<template>
  <div class="page-wrap">
    <PageHeader
      title="公开财报数据质量看板"
      subtitle="按上市公司监控公开财报同步批次完整性、勾稽状态、缺失率超阈值阻断及异常行修正闭环"
      code="P-05"
    >
      <template #actions>
        <el-select v-model="selectedBatchId" style="width: 290px" placeholder="选择采集/同步批次" @change="loadIssues">
          <el-option
            v-for="b in filteredBatches"
            :key="b.batch_id"
            :label="batchLabel(b)"
            :value="b.batch_id"
          />
        </el-select>
        <el-button v-if="canOperate" type="primary" :disabled="!selectedBatchId" @click="revalidate">重新校验</el-button>
        <el-button v-if="canViewIssues" @click="router.push('/p-04')">公开数据源与同步</el-button>
      </template>
    </PageHeader>

    <div v-if="currentBatch?.is_blocked" class="notice-bar danger">
      <span>
        <strong>质量阻断告警：</strong>当前批次关键科目缺失率（{{ currentBatch.missing_rate }}%）超过系统阈值，后续指标计算已自动拦截，请修正以下异常行后重新校验。
      </span>
    </div>

    <div class="kpi-grid">
      <KpiCard
        label="批次质量评分"
        :value="currentBatch?.quality_score ?? '—'"
        unit="/ 100"
        tone="primary"
        :hint="`总行 ${currentBatch?.total_rows ?? 0} · 成功 ${currentBatch?.success_rows ?? 0}`"
      />
      <KpiCard
        label="关键科目缺失率"
        :value="currentBatch?.missing_rate ?? '—'"
        :unit="currentBatch?.missing_rate != null ? '%' : ''"
        :tone="(currentBatch?.missing_rate || 0) > 1 ? 'danger' : 'success'"
        :hint="`异常隔离 ${currentBatch?.error_rows ?? 0} 行`"
      />
      <KpiCard
        label="待修正异常项"
        :value="canViewIssues ? issues.filter((i) => i.handle_status === 0).length : (currentBatch?.error_rows ?? 0)"
        unit="项"
        :tone="(canViewIssues ? issues.some((i) => i.handle_status === 0) : (currentBatch?.error_rows ?? 0) > 0) ? 'warning' : 'success'"
        :hint="canViewIssues ? `已解决 ${issues.filter((i) => i.handle_status !== 0).length} 项` : '汇总视角'"
      />
      <KpiCard
        label="下游分析状态"
        :value="currentBatch ? (currentBatch.is_blocked ? '已阻断' : '正常放行') : '—'"
        :tone="currentBatch?.is_blocked ? 'danger' : 'success'"
        hint="由参数 quality.missing_threshold 控制"
      />
    </div>

    <div class="surface-card">
      <div class="section-head">
        <h2>质量异常明细与原始数据溯源</h2>
        <span class="section-sub">
          {{ companyStore.currentCompany ? `${companyStore.currentCompany.short_name} · ` : '全部上市公司 · ' }}共 {{ filteredBatches.length }} / {{ batchTotal }} 个批次
        </span>
      </div>

      <div v-if="!canViewIssues" class="notice-bar">
        <span>当前角色（{{ auth.roleName }}）仅具备批次质量汇总查看权限；原始异常行明细与修正闭环由财务分析师、系统管理员或审计员操作。</span>
      </div>

      <el-table v-else :data="issues" v-loading="loading">
        <el-table-column prop="row_no" label="原始行号" width="95" align="center" />
        <el-table-column prop="account_name" label="涉及科目" width="135" />
        <el-table-column prop="issue_type" label="问题类型" width="135" />
        <el-table-column prop="issue_desc" label="问题描述" min-width="230" />
        <el-table-column label="原始数据" width="110">
          <template #default="{ row }">
            <el-button size="small" link type="primary" @click="inspectPayload(row)">查看载荷</el-button>
          </template>
        </el-table-column>
        <el-table-column label="状态" width="100">
          <template #default="{ row }">
            <el-tag :type="row.handle_status === 0 ? 'warning' : 'success'" size="small" effect="light">
              {{ row.handle_status === 0 ? '待修正' : '已修正' }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column v-if="canOperate" label="操作" width="120" fixed="right">
          <template #default="{ row }">
            <el-button v-if="row.handle_status === 0" size="small" type="primary" link @click="resolveIssue(row)">标记已修正</el-button>
            <span v-else class="section-sub">已完成</span>
          </template>
        </el-table-column>
      </el-table>
    </div>

    <el-drawer v-model="payloadDrawer" title="原始数据行载荷溯源" size="420px">
      <pre style="margin: 0; background: #F8FAFC; padding: 14px; border-radius: 8px; white-space: pre-wrap">{{ payloadText }}</pre>
    </el-drawer>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { ElMessage } from 'element-plus';
import http, { unwrap, type PageResult } from '@/api/http';
import { useAuthStore } from '@/stores/auth';
import { useCompanyStore } from '@/stores/company';
import PageHeader from '@/components/PageHeader.vue';
import KpiCard from '@/components/KpiCard.vue';

const router = useRouter();
const auth = useAuthStore();
const companyStore = useCompanyStore();
const canViewIssues = computed(() => auth.hasRole('admin', 'analyst', 'auditor'));
const canOperate = computed(() => auth.hasRole('admin', 'analyst'));

const loading = ref(false);
const batches = ref<Array<Record<string, any>>>([]);
const batchTotal = ref(0);
const issues = ref<Array<Record<string, any>>>([]);
const selectedBatchId = ref<number | undefined>(undefined);
const payloadDrawer = ref(false);
const payloadText = ref('');

const filteredBatches = computed(() => {
  if (companyStore.selectedCompanyId === null) return batches.value;
  const matched = batches.value.filter(
    (b) => !b.company_id || b.company_id === companyStore.selectedCompanyId
  );
  return matched.length ? matched : batches.value;
});

const currentBatch = computed(
  () => filteredBatches.value.find((b) => b.batch_id === selectedBatchId.value) || filteredBatches.value[0]
);

function batchLabel(b: Record<string, any>): string {
  const cname = b.company_id ? `${companyStore.getCompanyShortName(b.company_id)} · ` : '';
  return `${cname}${b.batch_no} · 评分 ${b.quality_score ?? '—'}`;
}

async function loadBatches() {
  loading.value = true;
  try {
    await companyStore.ensureLoaded();
    const res = await unwrap<PageResult<Record<string, any>>>(
      http.get('/etl-batches', {
        params: {
          company_id: companyStore.selectedCompanyId ?? undefined,
          page: 1,
          page_size: 50,
        },
      })
    );
    batches.value = res.items;
    batchTotal.value = res.total;
    const pool = filteredBatches.value;
    if (pool.length > 0 && (!selectedBatchId.value || !pool.some((b) => b.batch_id === selectedBatchId.value))) {
      selectedBatchId.value = pool.find((b) => b.is_blocked)?.batch_id || pool[0].batch_id;
    } else if (pool.length === 0) {
      selectedBatchId.value = undefined;
      issues.value = [];
    }
    if (canViewIssues.value && selectedBatchId.value) {
      await loadIssues();
    }
  } finally {
    loading.value = false;
  }
}

async function loadIssues() {
  if (!selectedBatchId.value || !canViewIssues.value) return;
  issues.value = await unwrap<Array<Record<string, any>>>(
    http.get('/quality-issues', { params: { batch_id: selectedBatchId.value } })
  );
}

async function revalidate() {
  if (!selectedBatchId.value) return;
  const res = await unwrap<{ quality_score: number; is_blocked: boolean }>(
    http.post(`/etl-batches/${selectedBatchId.value}/validate`)
  );
  ElMessage.success(`重算完成：评分 ${res.quality_score}（${res.is_blocked ? '存在阻断' : '已放行'}）`);
  await loadBatches();
}

async function resolveIssue(row: Record<string, any>) {
  await unwrap(http.post(`/quality-issues/${row.issue_id}/resolve`, { handle_status: 1, note: '人工核对修正' }));
  ElMessage.success('已标记修正并刷新批次评分');
  await loadBatches();
}

function inspectPayload(row: Record<string, any>) {
  payloadText.value = typeof row.raw_payload === 'string' ? row.raw_payload : JSON.stringify(row.raw_payload, null, 2);
  payloadDrawer.value = true;
}

watch(
  () => companyStore.selectedCompanyId,
  () => {
    selectedBatchId.value = undefined;
    loadBatches();
  }
);

onMounted(loadBatches);
</script>
