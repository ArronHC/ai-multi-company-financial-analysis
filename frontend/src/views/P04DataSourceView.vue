<template>
  <div class="page-wrap">
    <PageHeader
      title="公开财报数据源与归档"
      subtitle="统一对接交易所与公开财报披露接口，支持多上市公司一键同步真实年报/季报、定时调度与只读原始归档"
      code="P-04"
    >
      <template #actions>
        <el-button v-if="canExtract" type="success" :loading="syncing" @click="openSyncDialog">
          一键同步公开真实财报
        </el-button>
        <el-button @click="router.push('/p-05')">查看数据质量看板</el-button>
        <el-button v-if="isAdmin" type="primary" @click="openDsDialog">新增公开数据源</el-button>
      </template>
    </PageHeader>

    <div class="surface-card">
      <el-tabs v-model="activeTab" class="clean-tabs">
        <el-tab-pane :label="`公开财报数据源 (${filteredSources.length})`" name="sources">
          <div class="toolbar-row">
            <div class="toolbar-group">
              <span class="section-sub">
                当前视角：{{ companyStore.currentCompany ? companyStore.getCompanyLabel(companyStore.selectedCompanyId) : `全部上市公司 (${companyStore.companies.length} 家)` }}
              </span>
            </div>
            <el-button size="small" @click="loadData">刷新列表</el-button>
          </div>

          <el-table :data="filteredSources" v-loading="loading">
            <el-table-column label="关联上市公司" width="160">
              <template #default="{ row }">
                <div style="font-weight: 600">
                  {{ row.company_id ? companyStore.getCompanyShortName(row.company_id) : '全局公开源' }}
                </div>
                <div v-if="sourceStockCode(row)" class="section-sub">{{ sourceStockCode(row) }}</div>
              </template>
            </el-table-column>
            <el-table-column label="数据源" min-width="190">
              <template #default="{ row }">
                <div style="font-weight: 600">{{ row.source_name }}</div>
                <div class="section-sub">{{ row.source_code }}</div>
              </template>
            </el-table-column>
            <el-table-column label="类型" width="130">
              <template #default="{ row }">
                <el-tag size="small" effect="plain">{{ SOURCE_TYPE_LABELS[row.source_type] || row.source_type }}</el-tag>
              </template>
            </el-table-column>
            <el-table-column label="清洗策略" width="160">
              <template #default="{ row }">{{ CLEAN_STRATEGY_LABELS[row.clean_strategy] || row.clean_strategy }}</template>
            </el-table-column>
            <el-table-column prop="extract_freq" label="调度 Cron" width="115">
              <template #default="{ row }"><span class="mono-chip">{{ row.extract_freq || '手动' }}</span></template>
            </el-table-column>
            <el-table-column label="最近质量分" width="105" align="right">
              <template #default="{ row }"><span class="tabular" style="font-weight: 600">{{ row.quality_score ?? '—' }}</span></template>
            </el-table-column>
            <el-table-column prop="last_sync_at" label="最近同步时间" width="165" />
            <el-table-column v-if="canExtract || isAdmin" label="操作" width="220" fixed="right">
              <template #default="{ row }">
                <el-button v-if="isAdmin" size="small" link type="primary" @click="testConn(row)">测试连接</el-button>
                <el-button v-if="canExtract" size="small" link type="success" @click="triggerExtract(row)">立即抽取</el-button>
                <el-button v-if="isAdmin" size="small" link @click="openSchedule(row)">调度配置</el-button>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>

        <el-tab-pane :label="`原始归档与血缘 (${archives.length})`" name="archives">
          <div class="notice-bar" style="margin-bottom: 14px">
            <span>公开财报原始归档严格只读，按系统参数保留期限存储，支持审计人员按批次号回溯来源披露平台与哈希摘要。</span>
          </div>
          <el-table :data="archives" size="small">
            <el-table-column prop="batch_no" label="批次号" width="155">
              <template #default="{ row }"><span class="mono-chip">{{ row.batch_no }}</span></template>
            </el-table-column>
            <el-table-column prop="file_name" label="归档文件名" width="200" show-overflow-tooltip />
            <el-table-column prop="storage_key" label="归档路径" min-width="210" show-overflow-tooltip />
            <el-table-column prop="file_hash" label="摘要校验" width="175" show-overflow-tooltip />
            <el-table-column prop="row_count" label="总行数" width="90" align="right" />
            <el-table-column prop="retain_until" label="保留至" width="115" />
          </el-table>
        </el-tab-pane>
      </el-tabs>
    </div>

    <!-- 一键同步公开真实财报弹窗 -->
    <el-dialog v-model="syncDialog" title="一键同步公开真实财报" width="500px">
      <div class="notice-bar" style="margin-bottom: 14px">
        <span>将从公开财报披露源同步所选上市公司指定报告期的资产负债表、利润表与现金流量表，并自动刷新勾稽与核心指标。</span>
      </div>
      <el-form label-width="100px">
        <el-form-item label="目标公司">
          <el-select v-model="syncForm.company_ids" multiple style="width: 100%" placeholder="留空表示同步全部观察公司">
            <el-option
              v-for="c in companyStore.companies"
              :key="c.company_id"
              :label="`${c.short_name || c.company_name} (${c.stock_code})`"
              :value="c.company_id"
            />
          </el-select>
        </el-form-item>
        <el-form-item label="目标报告期">
          <el-select v-model="syncForm.periods" multiple style="width: 100%" placeholder="留空表示同步全部标准报告期">
            <el-option
              v-for="p in companyStore.availablePeriods"
              :key="p.period"
              :label="`${p.label} (${p.period})`"
              :value="p.period"
            />
          </el-select>
        </el-form-item>
        <el-form-item label="同步模式">
          <el-switch
            v-model="syncForm.use_local_snapshot"
            active-text="优先使用本地已验证快照（快速重入库）"
            inactive-text="实时拉取东方财富"
          />
          <div class="section-sub" style="margin-top: 4px">
            默认开启以防止外网波动超时；关闭开关即可实时请求东方财富 F10 公开财报接口（超时 60s）
          </div>
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="syncDialog = false">取消</el-button>
        <el-button type="success" :loading="syncing" @click="runSyncPublic">立即同步公开财报</el-button>
      </template>
    </el-dialog>

    <!-- 新增公开数据源弹窗 -->
    <el-dialog v-model="dsDialog" title="新增公开财报数据源配置" width="490px">
      <el-form label-width="105px">
        <el-form-item label="关联上市公司">
          <el-select v-model="dsForm.company_id" style="width: 100%">
            <el-option
              v-for="c in companyStore.companies"
              :key="c.company_id"
              :label="`${c.company_name} (${c.stock_code})`"
              :value="c.company_id"
            />
          </el-select>
        </el-form-item>
        <el-form-item label="数据源编码" required><el-input v-model="dsForm.source_code" placeholder="如 DS-CNINFO-001" /></el-form-item>
        <el-form-item label="数据源名称" required><el-input v-model="dsForm.source_name" placeholder="如 巨潮资讯公开年报接口" /></el-form-item>
        <el-form-item label="类型" required>
          <el-select v-model="dsForm.source_type" style="width: 100%">
            <el-option label="公开财报接口" value="public_api" />
            <el-option label="公开财报文件上传" value="file" />
          </el-select>
        </el-form-item>
        <el-form-item label="接口地址" required><el-input v-model="dsForm.endpoint" placeholder="https://www.cninfo.com.cn/new/disclosure" /></el-form-item>
        <el-form-item label="访问凭证">
          <el-input
            v-model="dsForm.token"
            type="password"
            show-password
            placeholder="公开披露源可留空（保存非空凭证需配置 CREDENTIAL_SECRET）"
          />
        </el-form-item>
        <el-form-item label="清洗策略">
          <el-select v-model="dsForm.clean_strategy" style="width: 100%">
            <el-option v-for="(label, key) in CLEAN_STRATEGY_LABELS" :key="key" :label="label" :value="key" />
          </el-select>
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="dsDialog = false">取消</el-button>
        <el-button type="primary" @click="saveSource">保存</el-button>
      </template>
    </el-dialog>

    <el-dialog v-model="schedDialog" title="配置同步调度计划" width="440px">
      <el-form label-width="110px">
        <el-form-item label="Cron 表达式"><el-input v-model="schedForm.extract_freq" /></el-form-item>
        <el-form-item label="失败重试次数"><el-input-number v-model="schedForm.retry_times" :min="0" :max="10" /></el-form-item>
        <el-form-item label="重试间隔(秒)"><el-input-number v-model="schedForm.retry_interval_sec" :min="10" :max="3600" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="schedDialog = false">取消</el-button>
        <el-button type="primary" @click="saveSchedule">保存计划</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue';
import { useRouter } from 'vue-router';
import { ElMessage } from 'element-plus';
import http, { unwrap } from '@/api/http';
import { useAuthStore } from '@/stores/auth';
import { useCompanyStore } from '@/stores/company';
import PageHeader from '@/components/PageHeader.vue';
import { CLEAN_STRATEGY_LABELS, SOURCE_TYPE_LABELS } from '@/utils/format';

const router = useRouter();
const auth = useAuthStore();
const companyStore = useCompanyStore();
const isAdmin = computed(() => auth.hasRole('admin'));
const canExtract = computed(() => auth.hasRole('admin', 'analyst'));

const loading = ref(false);
const syncing = ref(false);
const activeTab = ref('sources');
const sources = ref<Array<Record<string, any>>>([]);
const archives = ref<Array<Record<string, any>>>([]);
const dsDialog = ref(false);
const syncDialog = ref(false);
const schedDialog = ref(false);
const activeSourceId = ref(0);

const syncForm = reactive({
  company_ids: [] as number[],
  periods: [] as string[],
  use_local_snapshot: true,
});

const dsForm = reactive({
  source_code: '',
  source_name: '',
  source_type: 'public_api',
  company_id: 1,
  endpoint: 'https://www.cninfo.com.cn/new/disclosure',
  token: '',
  extract_freq: '0 6 * * *',
  clean_strategy: 'standard',
});
const schedForm = reactive({ extract_freq: '0 6 * * *', retry_times: 3, retry_interval_sec: 60 });

const filteredSources = computed(() => {
  if (companyStore.selectedCompanyId === null) return sources.value;
  return sources.value.filter(
    (s) => !s.company_id || s.company_id === companyStore.selectedCompanyId
  );
});

function sourceStockCode(row: Record<string, any>): string {
  if (row.stock_code) return row.stock_code;
  if (row.company_id) {
    const comp = companyStore.companies.find((c) => c.company_id === row.company_id);
    return comp?.stock_code || '';
  }
  return '全市场公开披露';
}

function openSyncDialog() {
  syncForm.company_ids =
    companyStore.selectedCompanyId !== null
      ? [companyStore.selectedCompanyId]
      : [...companyStore.allCompanyIds];
  syncForm.periods = [companyStore.selectedPeriod];
  syncForm.use_local_snapshot = true;
  syncDialog.value = true;
}

function openDsDialog() {
  dsForm.company_id = companyStore.effectiveCompanyId;
  dsForm.source_code = '';
  dsForm.source_name = '';
  dsForm.token = '';
  dsDialog.value = true;
}

async function runSyncPublic() {
  syncing.value = true;
  try {
    const periods = syncForm.periods.length ? syncForm.periods : undefined;
    const isAllSelected =
      syncForm.company_ids.length === 0 ||
      syncForm.company_ids.length >= companyStore.companies.length;

    let syncedTotal = 0;
    let lastMsg = '';
    if (isAllSelected) {
      const res = await unwrap<Record<string, any>>(
        http.post(
          '/data-sources/sync-public',
          {
            periods,
            use_local_snapshot: syncForm.use_local_snapshot,
          },
          { timeout: 60000 }
        )
      );
      syncedTotal = Number(res?.synced_statements ?? res?.synced_count ?? res?.companies_synced ?? 0);
      lastMsg = res?.message || '';
    } else {
      for (const cid of syncForm.company_ids) {
        const res = await unwrap<Record<string, any>>(
          http.post(
            '/data-sources/sync-public',
            {
              company_id: cid,
              periods,
              use_local_snapshot: syncForm.use_local_snapshot,
            },
            { timeout: 60000 }
          )
        );
        syncedTotal += Number(res?.synced_statements ?? res?.synced_count ?? 0);
        if (res?.message) lastMsg = res.message;
      }
    }
    ElMessage.success(
      lastMsg || `公开真实财报同步完成（同步 ${syncedTotal} 份报表）`
    );
    syncDialog.value = false;
    await Promise.all([companyStore.loadCompanies(true), loadData()]);
  } finally {
    syncing.value = false;
  }
}

async function loadData() {
  loading.value = true;
  try {
    await companyStore.ensureLoaded();
    const [s, a] = await Promise.all([
      unwrap<Array<Record<string, any>>>(http.get('/data-sources')),
      unwrap<Array<Record<string, any>>>(http.get('/archives')),
    ]);
    sources.value = s;
    archives.value = a;
  } finally {
    loading.value = false;
  }
}

async function testConn(row: Record<string, any>) {
  const res = await unwrap<{ connected: boolean; message: string; latency_ms: number }>(
    http.post(`/data-sources/${row.source_id}/test`)
  );
  if (res.connected) {
    ElMessage.success(`${res.message}（延迟 ${res.latency_ms}ms）`);
  } else {
    ElMessage.warning(`${res.message}（延迟 ${res.latency_ms}ms）`);
  }
}

async function triggerExtract(row: Record<string, any>) {
  const res = await unwrap<{ batch_no: string; success_rows: number; error_rows: number }>(
    http.post(`/data-sources/${row.source_id}/extract`, { idempotency_key: `ui-${row.source_id}-${Date.now()}` })
  );
  ElMessage.success(`批次 ${res.batch_no} 抽取完成：成功 ${res.success_rows} 行，异常 ${res.error_rows} 行`);
  await loadData();
}

function openSchedule(row: Record<string, any>) {
  activeSourceId.value = row.source_id;
  schedForm.extract_freq = row.extract_freq || '0 6 * * *';
  schedForm.retry_times = row.retry_times ?? 3;
  schedForm.retry_interval_sec = row.retry_interval_sec ?? 60;
  schedDialog.value = true;
}

async function saveSchedule() {
  await unwrap(http.put(`/data-sources/${activeSourceId.value}/schedule`, schedForm));
  ElMessage.success('调度计划已保存');
  schedDialog.value = false;
  await loadData();
}

async function saveSource() {
  const payload = {
    ...dsForm,
    token: dsForm.token.trim() ? dsForm.token.trim() : undefined,
  };
  await unwrap(http.post('/data-sources', payload));
  ElMessage.success('公开数据源已保存');
  dsDialog.value = false;
  await loadData();
}

onMounted(loadData);
</script>
