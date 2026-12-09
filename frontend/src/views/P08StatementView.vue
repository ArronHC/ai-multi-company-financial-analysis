<template>
  <div class="page-wrap">
    <PageHeader
      title="真实财报解析与版本口径"
      subtitle="按上市公司与法定报告期查看三大报表公开溯源明细；遵循 CR-01 多版本口径规范，人工复核与勾稽通过后切换唯一生效版本"
      code="P-08"
    >
      <template #actions>
        <el-select
          :model-value="activeCompanyId"
          style="width: 205px"
          @change="onCompanyChange"
        >
          <el-option
            v-for="c in companyStore.companies"
            :key="c.company_id"
            :label="`${c.short_name || c.company_name} (${c.stock_code})`"
            :value="c.company_id"
          />
        </el-select>
        <el-select
          v-model="filterPeriod"
          clearable
          placeholder="全部报告期"
          style="width: 165px"
          @change="loadVersions"
        >
          <el-option label="全部报告期" value="" />
          <el-option
            v-for="p in companyStore.availablePeriods"
            :key="p.period"
            :label="`${p.label} (${p.period})`"
            :value="p.period"
          />
        </el-select>
        <el-button v-if="canMultiPeriod" @click="comparePeriod">多期报表对比</el-button>
        <el-button v-if="canDiff" @click="compareVersions">同期间版本对比</el-button>
        <el-button v-if="isAnalyst" type="primary" @click="activeTab = 'upload'">上传新报表</el-button>
      </template>
    </PageHeader>

    <!-- 真实公开财报溯源条 -->
    <div v-if="activeDetail" class="provenance-bar">
      <div class="prov-main">
        <div class="prov-title">
          <strong>{{ currentCompanyLabel }}</strong>
          <el-tag size="small" type="primary" effect="dark">
            {{ formatPeriodLabel(activeDetail.header.period, activeDetail.header.report_type) }}
          </el-tag>
          <el-tag size="small" effect="plain">
            {{ STMT_TYPE_LABELS[activeDetail.header.stmt_type] || activeDetail.header.stmt_type }}
          </el-tag>
          <span class="mono-chip">{{ activeDetail.header.version }}</span>
        </div>
        <div class="prov-meta">
          <span><strong>公开来源：</strong>{{ activeDetail.header.source_name || currentCompanyObj?.source_name || '交易所公开披露财报' }}</span>
          <span>·</span>
          <span><strong>报告截止日：</strong>{{ activeDetail.header.report_date || '—' }}</span>
          <span>·</span>
          <span><strong>公告披露日：</strong>{{ activeDetail.header.disclosure_date || '—' }}</span>
          <span>·</span>
          <span><strong>会计准则：</strong>{{ activeDetail.header.accounting_standard || '中国企业会计准则 (CAS)' }}</span>
        </div>
      </div>
      <div class="prov-actions">
        <a
          v-if="activeDetail.header.source_url"
          :href="activeDetail.header.source_url"
          target="_blank"
          rel="noopener noreferrer"
          class="source-link-btn"
        >
          查看原始公告来源 ↗
        </a>
        <el-tag :type="activeDetail.header.is_active ? 'success' : 'warning'" effect="light">
          {{ activeDetail.header.is_active ? '生效口径只读' : '候选/历史版本' }}
        </el-tag>
      </div>
    </div>

    <div class="surface-card">
      <el-tabs v-model="activeTab" class="clean-tabs">
        <!-- Tab 1: 版本列表与明细 -->
        <el-tab-pane v-if="canViewVersions" label="版本管理与报表明细" name="versions">
          <div class="toolbar-row">
            <div class="toolbar-group">
              <el-radio-group v-model="filterStmtType" size="small">
                <el-radio-button :value="0">全部报表</el-radio-button>
                <el-radio-button :value="1">资产负债表</el-radio-button>
                <el-radio-button :value="2">利润表</el-radio-button>
                <el-radio-button :value="3">现金流量表</el-radio-button>
              </el-radio-group>
            </div>
            <div class="toolbar-group">
              <el-button v-if="filterPeriod" size="small" plain @click="filterPeriod = ''; loadVersions()">
                查看该公司全部期间
              </el-button>
              <el-button size="small" @click="loadVersions">刷新</el-button>
            </div>
          </div>

          <el-table :data="filteredVersions" v-loading="loading" @row-click="selectVersion" highlight-current-row>
            <el-table-column label="报告期" width="135">
              <template #default="{ row }">
                <div style="font-weight: 600">{{ formatPeriodLabel(row.period, row.report_type) }}</div>
                <div class="section-sub">{{ row.period }}</div>
              </template>
            </el-table-column>
            <el-table-column label="报表类型" width="115">
              <template #default="{ row }">{{ STMT_TYPE_LABELS[row.stmt_type] || row.stmt_type }}</template>
            </el-table-column>
            <el-table-column prop="version" label="版本" width="80">
              <template #default="{ row }"><span class="mono-chip">{{ row.version }}</span></template>
            </el-table-column>
            <el-table-column label="公开来源 / 披露日" min-width="200" show-overflow-tooltip>
              <template #default="{ row }">
                <div>{{ row.source_name || row.source_file_name || '—' }}</div>
                <div class="section-sub">
                  {{ row.disclosure_date ? `披露日 ${row.disclosure_date}` : row.source_file_name || '' }}
                </div>
              </template>
            </el-table-column>
            <el-table-column label="校验进度" width="160">
              <template #default="{ row }">
                <el-space :size="6">
                  <el-tag :type="row.is_reviewed ? 'success' : 'warning'" size="small" effect="light">
                    {{ row.is_reviewed ? '已复核' : '待复核' }}
                  </el-tag>
                  <el-tag :type="row.is_reconciled ? 'success' : 'danger'" size="small" effect="light">
                    {{ row.is_reconciled ? '已勾稽' : '未勾稽' }}
                  </el-tag>
                </el-space>
              </template>
            </el-table-column>
            <el-table-column label="口径状态" width="105">
              <template #default="{ row }">
                <el-tag :type="row.is_active ? 'primary' : 'info'" size="small" :effect="row.is_active ? 'dark' : 'plain'">
                  {{ row.is_active ? '当前生效' : '历史/候选' }}
                </el-tag>
              </template>
            </el-table-column>
            <el-table-column label="操作" width="255" fixed="right">
              <template #default="{ row }">
                <el-button size="small" link type="primary" @click.stop="selectVersion(row)">查看明细</el-button>
                <el-button v-if="canReview && !row.is_active" size="small" link type="warning" @click.stop="openReview(row)">复核</el-button>
                <el-button v-if="isAnalyst && !row.is_active" size="small" link type="success" @click.stop="runReconcile(row)">勾稽</el-button>
                <el-button v-if="canReview && !row.is_active" size="small" link type="danger" @click.stop="activateVersion(row)">设为生效</el-button>
              </template>
            </el-table-column>
          </el-table>

          <div v-if="activeDetail" class="detail-panel">
            <div class="section-head">
              <h2>
                报表明细：{{ currentCompanyLabel }} · {{ formatPeriodLabel(activeDetail.header.period, activeDetail.header.report_type) }}
                {{ STMT_TYPE_LABELS[activeDetail.header.stmt_type] }} {{ activeDetail.header.version }}
              </h2>
              <span class="section-sub">金额原值单位：万元（附亿元换算参考，空值以“—”展示）</span>
            </div>
            <el-table :data="activeDetail.lines" size="small" max-height="400">
              <el-table-column prop="line_no" label="行次" width="65" />
              <el-table-column prop="account_code" label="科目编码" width="130">
                <template #default="{ row }"><span class="mono-chip">{{ row.account_code }}</span></template>
              </el-table-column>
              <el-table-column prop="account_name" label="科目名称" min-width="180" />
              <el-table-column label="金额（万元）" width="160" align="right">
                <template #default="{ row }">
                  <span class="tabular" style="font-weight: 600">{{ fmtMoneyWan(row.amount) }}</span>
                </template>
              </el-table-column>
              <el-table-column label="折合亿元参考" width="140" align="right">
                <template #default="{ row }">
                  <span class="tabular section-sub">{{ formatWanToYi(row.amount) }}</span>
                </template>
              </el-table-column>
              <el-table-column label="解析置信度" width="110" align="center">
                <template #default="{ row }">
                  <el-tag
                    :type="(row.is_low_confidence ?? row.parse_confidence < 80) ? 'danger' : 'success'"
                    size="small"
                    effect="plain"
                  >
                    {{ row.parse_confidence }}%
                  </el-tag>
                </template>
              </el-table-column>
              <el-table-column v-if="isAnalyst" label="操作" width="90" align="center">
                <template #default="{ row }">
                  <el-button v-if="!activeDetail.header.is_active" size="small" link type="primary" @click="editLineAmount(row)">
                    修正
                  </el-button>
                  <span v-else class="section-sub">只读</span>
                </template>
              </el-table-column>
            </el-table>
          </div>
        </el-tab-pane>

        <!-- Tab 2: 上传解析 -->
        <el-tab-pane v-if="isAnalyst" label="上传新报表 (CR-01)" name="upload">
          <div class="notice-bar" style="margin-bottom: 18px">
            <span>系统会在上传前自动执行重复预检查。若同公司同报告期同类型已存在报表，需经您二次确认后生成独立候选新版本，绝不原地覆盖历史生效口径。</span>
          </div>
          <el-form label-width="110px" style="max-width: 560px">
            <el-form-item label="目标上市公司" required>
              <el-select v-model="uploadForm.company_id" style="width: 100%">
                <el-option
                  v-for="c in companyStore.companies"
                  :key="c.company_id"
                  :label="`${c.company_name} (${c.stock_code})`"
                  :value="c.company_id"
                />
              </el-select>
            </el-form-item>
            <el-form-item label="报表类型" required>
              <el-select v-model="uploadForm.stmt_type" style="width: 100%">
                <el-option label="资产负债表" :value="1" />
                <el-option label="利润表" :value="2" />
                <el-option label="现金流量表" :value="3" />
              </el-select>
            </el-form-item>
            <el-form-item label="法定报告期" required>
              <el-input v-model="uploadForm.period" placeholder="格式 YYYY-MM，如 2025-12（年报）或 2026-09（三季报）" />
            </el-form-item>
            <el-form-item label="解析模板" required>
              <el-select v-model="uploadForm.template_id" style="width: 100%">
                <el-option v-for="t in templates" :key="t.template_id" :label="t.template_name" :value="t.template_id" />
              </el-select>
            </el-form-item>
            <el-form-item label="选择文件">
              <input type="file" accept=".xlsx,.xls,.csv,.pdf" @change="onFilePick" />
              <div class="section-sub" style="margin-top: 4px">支持 CSV / XLSX / 文本型 PDF；未选择文件时将使用标准科目样本上传</div>
            </el-form-item>
            <el-form-item>
              <el-button type="primary" :loading="uploading" @click="handleUpload">开始智能解析</el-button>
            </el-form-item>
          </el-form>
        </el-tab-pane>

        <!-- Tab 3: 模板与科目映射 -->
        <el-tab-pane v-if="canViewMappings" label="模板与科目映射" name="mappings">
          <div class="toolbar-row">
            <span class="section-sub">维护上市公司原始科目名称至企业会计准则标准编码的映射规则（同模板下标准科目防冲突）</span>
            <el-button size="small" type="primary" @click="mapDialog = true">新增科目映射</el-button>
          </div>
          <el-table :data="mappings" size="small">
            <el-table-column prop="source_account_name" label="源报表科目名称" min-width="180" />
            <el-table-column prop="std_code" label="标准科目编码" width="160">
              <template #default="{ row }"><span class="mono-chip">{{ row.std_code }}</span></template>
            </el-table-column>
            <el-table-column label="映射状态" width="110">
              <template #default><el-tag size="small" type="success" effect="light">已对齐</el-tag></template>
            </el-table-column>
          </el-table>
        </el-tab-pane>
      </el-tabs>
    </div>

    <!-- 对比与勾稽结果抽屉 -->
    <el-drawer v-model="drawerOpen" :title="drawerTitle" size="640px">
      <el-table v-if="drawerMode === 'recon'" :data="reconItems" size="small">
        <el-table-column prop="rule_name" label="勾稽规则" min-width="160" />
        <el-table-column label="差额(万元)" width="120" align="right">
          <template #default="{ row }"><span class="tabular">{{ fmtMoneyWan(row.diff_value) }}</span></template>
        </el-table-column>
        <el-table-column label="结论" width="90">
          <template #default="{ row }">
            <el-tag :type="row.check_status ? 'success' : 'danger'" size="small">{{ row.check_status ? '通过' : '偏差' }}</el-tag>
          </template>
        </el-table-column>
      </el-table>

      <el-table v-else-if="drawerMode === 'diff'" :data="diffRows" size="small">
        <el-table-column prop="account_name" label="科目名称" min-width="140" />
        <el-table-column label="旧版本(万元)" width="125" align="right">
          <template #default="{ row }"><span class="tabular">{{ fmtMoneyWan(row.left_amount) }}</span></template>
        </el-table-column>
        <el-table-column label="新版本(万元)" width="125" align="right">
          <template #default="{ row }"><span class="tabular">{{ fmtMoneyWan(row.right_amount) }}</span></template>
        </el-table-column>
        <el-table-column label="差异(万元)" width="110" align="right">
          <template #default="{ row }">
            <span class="tabular" :style="{ color: Number(row.diff) !== 0 ? 'var(--amber)' : 'var(--muted)', fontWeight: 600 }">
              {{ fmtSigned(row.diff) }}
            </span>
          </template>
        </el-table-column>
      </el-table>

      <el-table v-else-if="drawerMode === 'period'" :data="periodRows" size="small">
        <el-table-column prop="account_name" label="报表科目" min-width="135" fixed />
        <el-table-column v-for="(p, idx) in periodColumns" :key="p" :label="`${formatPeriodLabel(p)}`" width="125" align="right">
          <template #default="{ row }">
            <span class="tabular">{{ formatWanToYi(Array.isArray(row.values) ? row.values[idx] : row.values?.[p]) }}</span>
          </template>
        </el-table-column>
        <el-table-column label="最新变动" width="105" align="right">
          <template #default="{ row }">
            <span
              class="tabular"
              :style="{ color: row.alert_flag ? 'var(--danger)' : 'var(--ink)', fontWeight: row.alert_flag ? 700 : 500 }"
            >
              {{ fmtSigned(latestMomPct(row.mom_pct), '%') }}
            </span>
          </template>
        </el-table-column>
      </el-table>
    </el-drawer>

    <el-dialog v-model="mapDialog" title="新增科目映射" width="420px">
      <el-form label-width="105px">
        <el-form-item label="原始科目名称" required><el-input v-model="mapForm.source_account_name" /></el-form-item>
        <el-form-item label="标准科目编码" required><el-input v-model="mapForm.std_code" placeholder="如 REV / CASH / AR" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="mapDialog = false">取消</el-button>
        <el-button type="primary" @click="saveMapping">保存映射</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { ElMessage, ElMessageBox } from 'element-plus';
import http, { unwrap } from '@/api/http';
import { useAuthStore } from '@/stores/auth';
import { useCompanyStore } from '@/stores/company';
import PageHeader from '@/components/PageHeader.vue';
import { STMT_TYPE_LABELS, fmtMoneyWan, fmtSigned, formatPeriodLabel, formatWanToYi } from '@/utils/format';

const auth = useAuthStore();
const companyStore = useCompanyStore();

const isAnalyst = computed(() => auth.hasRole('analyst'));
const canReview = computed(() => auth.hasRole('analyst', 'cfo'));
const canViewVersions = computed(() => auth.hasRole('analyst', 'cfo', 'auditor', 'ir'));
const canViewTemplates = computed(() => auth.hasRole('analyst', 'admin', 'cfo'));
const canViewMappings = computed(() => auth.hasRole('analyst', 'admin'));
const canDiff = computed(() => auth.hasRole('analyst', 'cfo', 'auditor'));
const canMultiPeriod = computed(() => auth.hasRole('analyst', 'cfo', 'ir'));

const loading = ref(false);
const activeTab = ref(auth.hasRole('analyst', 'cfo', 'auditor', 'ir') ? 'versions' : 'mappings');
const filterStmtType = ref(0);
const filterPeriod = ref('');
const templates = ref<Array<Record<string, any>>>([]);
const mappings = ref<Array<Record<string, any>>>([]);
const versions = ref<Array<Record<string, any>>>([]);
const activeDetail = ref<{ header: Record<string, any>; lines: Array<Record<string, any>> } | null>(null);
const uploading = ref(false);
const pickedFile = ref<File | null>(null);
const mapDialog = ref(false);

const drawerOpen = ref(false);
const drawerTitle = ref('');
const drawerMode = ref<'recon' | 'diff' | 'period'>('recon');
const reconItems = ref<Array<Record<string, any>>>([]);
const diffRows = ref<Array<Record<string, any>>>([]);
const periodColumns = ref<string[]>([]);
const periodRows = ref<Array<Record<string, any>>>([]);

const activeCompanyId = computed(() => companyStore.effectiveCompanyId);
const currentCompanyObj = computed(() =>
  companyStore.companies.find((c) => c.company_id === activeCompanyId.value) || null
);
const currentCompanyLabel = computed(() => companyStore.getCompanyLabel(activeCompanyId.value));

const uploadForm = reactive({
  company_id: 1,
  stmt_type: 1,
  period: '2025-12',
  template_id: 1,
});
const mapForm = reactive({ template_id: 1, source_account_name: '', std_code: '' });

const filteredVersions = computed(() =>
  filterStmtType.value === 0 ? versions.value : versions.value.filter((v) => v.stmt_type === filterStmtType.value)
);

function onCompanyChange(cid: number) {
  companyStore.setCompany(cid);
  uploadForm.company_id = cid;
}

function latestMomPct(val: unknown): number | null {
  if (Array.isArray(val)) {
    for (let i = val.length - 1; i >= 0; i -= 1) {
      if (val[i] !== null && val[i] !== undefined) return Number(val[i]);
    }
    return null;
  }
  return val === null || val === undefined ? null : Number(val);
}

function onFilePick(e: Event) {
  const input = e.target as HTMLInputElement;
  pickedFile.value = input.files?.[0] || null;
}

async function loadVersions() {
  loading.value = true;
  try {
    await companyStore.ensureLoaded();
    uploadForm.company_id = activeCompanyId.value;
    uploadForm.period = filterPeriod.value || companyStore.selectedPeriod;

    const tasks: Array<Promise<unknown>> = [];
    if (canViewTemplates.value) {
      tasks.push(
        unwrap<Array<Record<string, any>>>(http.get('/statement-templates')).then((tpl) => {
          templates.value = tpl;
          if (tpl.length && !tpl.some((t) => t.template_id === uploadForm.template_id)) {
            uploadForm.template_id = tpl[0].template_id;
          }
        })
      );
    }
    if (canViewMappings.value) {
      tasks.push(
        unwrap<Array<Record<string, any>>>(http.get('/account-mappings', { params: { template_id: 1 } })).then((mp) => {
          mappings.value = mp;
        })
      );
    }
    if (canViewVersions.value) {
      tasks.push(
        unwrap<Array<Record<string, any>>>(
          http.get('/statement-versions', {
            params: {
              company_id: activeCompanyId.value,
              period: filterPeriod.value || undefined,
              stmt_type: filterStmtType.value || undefined,
            },
          })
        ).then(async (ver) => {
          versions.value = ver;
          if (ver.length) {
            const match = activeDetail.value && ver.find((x) => x.header_id === activeDetail.value!.header.header_id);
            await selectVersion(match || ver[0]);
          } else {
            activeDetail.value = null;
          }
        })
      );
    }
    await Promise.all(tasks);
  } finally {
    loading.value = false;
  }
}

async function selectVersion(row: Record<string, any>) {
  activeDetail.value = await unwrap(http.get(`/statement-versions/${row.header_id}`));
}

async function handleUpload() {
  const pre = await unwrap<{ exists: boolean }>(
    http.post('/statement-versions/precheck', {
      company_id: uploadForm.company_id,
      stmt_type: uploadForm.stmt_type,
      period: uploadForm.period,
    })
  );
  let confirmNew = false;
  if (pre.exists) {
    try {
      await ElMessageBox.confirm(
        `${companyStore.getCompanyShortName(uploadForm.company_id)} ${formatPeriodLabel(uploadForm.period)} 的 ${STMT_TYPE_LABELS[uploadForm.stmt_type]} 已存在。确认后将创建独立候选新版本，原有生效口径不受影响；取消则不写入。`,
        '确认生成候选新版本 (CR-01)',
        { confirmButtonText: '生成新版本', cancelButtonText: '取消', type: 'warning' }
      );
      confirmNew = true;
    } catch {
      ElMessage.info('已取消上传');
      return;
    }
  }
  uploading.value = true;
  try {
    const fd = new FormData();
    const file =
      pickedFile.value ||
      new File(['科目编码,金额\n1001,15000\n'], `${uploadForm.company_id}_${uploadForm.period}_sample.csv`, {
        type: 'text/csv',
      });
    fd.append('file', file);
    fd.append('company_id', String(uploadForm.company_id));
    fd.append('stmt_type', String(uploadForm.stmt_type));
    fd.append('period', uploadForm.period);
    fd.append('template_id', String(uploadForm.template_id));
    fd.append('confirm_new_version', String(confirmNew));
    const res = await unwrap<{ header: Record<string, any>; low_confidence_count: number }>(
      http.post('/statement-versions/upload', fd, { headers: { 'Content-Type': 'multipart/form-data' } })
    );
    ElMessage.success(`候选版本 ${res.header.version} 已生成（低置信度 ${res.low_confidence_count} 项）`);
    activeTab.value = 'versions';
    await loadVersions();
    await selectVersion(res.header);
  } finally {
    uploading.value = false;
  }
}

async function editLineAmount(row: Record<string, any>) {
  if (!activeDetail.value) return;
  const { value } = await ElMessageBox.prompt(`输入【${row.account_name}】修正后金额（万元）：`, '修正候选明细', {
    inputValue: String(row.amount),
  });
  await unwrap(
    http.put(`/statement-versions/${activeDetail.value.header.header_id}/lines/${row.stmt_id}`, {
      amount: Number(value),
      revision: activeDetail.value.header.revision,
    })
  );
  ElMessage.success('已修正金额并重置复核/勾稽状态');
  await loadVersions();
  await selectVersion(activeDetail.value.header);
}

async function openReview(row: Record<string, any>) {
  const { value } = await ElMessageBox.prompt('请填写人工复核与差异核对结论：', `人工复核 ${row.period} ${row.version}`, {
    inputValue: '科目映射与公开披露公告金额核对无误，同意进入勾稽校验',
  });
  await unwrap(
    http.post(`/statement-versions/${row.header_id}/reviews`, {
      review_note: value,
      approved: true,
      revision: row.revision,
    })
  );
  ElMessage.success('人工复核已通过');
  await loadVersions();
}

async function runReconcile(row: Record<string, any>) {
  const res = await unwrap<{ passed: boolean; items: Array<Record<string, any>> }>(
    http.post(`/statement-versions/${row.header_id}/reconcile`, { revision: row.revision })
  );
  reconItems.value = res.items;
  drawerMode.value = 'recon';
  drawerTitle.value = res.passed
    ? `勾稽校验通过 · ${formatPeriodLabel(row.period)} ${row.version}`
    : `勾稽发现偏差 · ${formatPeriodLabel(row.period)} ${row.version}`;
  drawerOpen.value = true;
  await loadVersions();
}

async function activateVersion(row: Record<string, any>) {
  await unwrap(
    http.post(`/statement-versions/${row.header_id}/activate`, {
      revision: row.revision,
      adjust_reason: '复核与勾稽通过后正式切换生效',
    })
  );
  ElMessage.success(`${row.version} 已生效，历史版本自动保留为只读`);
  await loadVersions();
}

async function compareVersions() {
  const targetType = filterStmtType.value || activeDetail.value?.header?.stmt_type || 1;
  const targetPeriod = activeDetail.value?.header?.period || filterPeriod.value || companyStore.selectedPeriod;
  const samePeriod = versions.value.filter((v) => v.period === targetPeriod && v.stmt_type === targetType);
  if (samePeriod.length < 2) return ElMessage.info('当前报告期与报表类型下不足两个版本可对比');
  const res = await unwrap<{ diffs: Array<Record<string, any>> }>(
    http.get('/statement-versions/diff', {
      params: { left_header_id: samePeriod[1].header_id, right_header_id: samePeriod[0].header_id },
    })
  );
  diffRows.value = res.diffs;
  drawerMode.value = 'diff';
  drawerTitle.value = `同期间版本差异（${formatPeriodLabel(samePeriod[0].period)} ${STMT_TYPE_LABELS[samePeriod[0].stmt_type]}：${samePeriod[1].version} vs ${samePeriod[0].version}）`;
  drawerOpen.value = true;
}

async function comparePeriod() {
  const targetType = filterStmtType.value || activeDetail.value?.header?.stmt_type || 2;
  // Fetch all versions of current company to collect multi periods cleanly
  const allVer = await unwrap<Array<Record<string, any>>>(
    http.get('/statement-versions', { params: { company_id: activeCompanyId.value, stmt_type: targetType } })
  );
  const periods = Array.from(new Set(allVer.filter((v) => v.is_active).map((v) => v.period))).sort();
  const queryPeriods =
    periods.length >= 2
      ? periods.slice(-4).join(',')
      : companyStore.fyPeriods
          .map((p) => p.period)
          .slice(0, 4)
          .sort()
          .join(',');
  const res = await unwrap<{ periods: string[]; rows: Array<Record<string, any>> }>(
    http.get('/statement-versions/multi-period', {
      params: { company_id: activeCompanyId.value, stmt_type: targetType, periods: queryPeriods },
    })
  );
  periodColumns.value = res.periods || queryPeriods.split(',');
  periodRows.value = res.rows;
  drawerMode.value = 'period';
  drawerTitle.value = `${companyStore.getCompanyShortName(activeCompanyId.value)} · 多期${STMT_TYPE_LABELS[targetType] || '报表'}对比`;
  drawerOpen.value = true;
}

async function saveMapping() {
  await unwrap(http.post('/account-mappings', mapForm));
  ElMessage.success('科目映射已保存');
  mapDialog.value = false;
  await loadVersions();
}

watch(
  () => companyStore.selectedPeriod,
  (p) => {
    filterPeriod.value = p;
    loadVersions();
  }
);

watch(
  () => companyStore.selectedCompanyId,
  () => {
    loadVersions();
  }
);

onMounted(async () => {
  await companyStore.ensureLoaded();
  filterPeriod.value = companyStore.selectedPeriod;
  await loadVersions();
});
</script>

<style scoped>
.provenance-bar {
  background: linear-gradient(90deg, #F8FAFC 0%, #EFF6FF 100%);
  border: 1px solid #BFDBFE;
  border-radius: 12px;
  padding: 14px 18px;
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 12px;
}
.prov-title {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
  font-size: 15px;
  color: var(--ink);
}
.prov-meta {
  margin-top: 6px;
  font-size: 12.5px;
  color: var(--ink-secondary);
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.prov-actions {
  display: flex;
  align-items: center;
  gap: 10px;
}
.source-link-btn {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 5px 12px;
  border-radius: 7px;
  background: var(--navy);
  color: #FFFFFF;
  text-decoration: none;
  font-size: 12.5px;
  font-weight: 500;
  transition: opacity 0.15s;
}
.source-link-btn:hover {
  opacity: 0.9;
}
.detail-panel {
  margin-top: 22px;
  padding-top: 18px;
  border-top: 1px dashed var(--line);
}
</style>
