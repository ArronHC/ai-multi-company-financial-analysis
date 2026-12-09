<template>
  <div class="page-wrap">
    <PageHeader
      title="智能报告中心"
      subtitle="一键生成多公司财务总览对比报告、单公司真实财报专项报告及 IR 脱敏材料；严格执行草稿 → 审核 → 正式发布（只读）流程"
      code="P-13"
    >
      <template #actions>
        <el-button v-if="canManageTemplate" @click="openTplDialog">管理报告模板</el-button>
        <el-button v-if="canGenerate" type="primary" @click="openGenDialog">智能生成新报告</el-button>
      </template>
    </PageHeader>

    <div class="report-split">
      <!-- 左侧报告列表 -->
      <div class="surface-card compact report-list-col">
        <div class="section-head">
          <h2>报告目录 ({{ reports.length }})</h2>
        </div>
        <div class="doc-list">
          <div
            v-for="r in reports"
            :key="r.report_id"
            class="doc-item"
            :class="{ active: selectedReport?.report_id === r.report_id }"
            @click="selectedReport = r"
          >
            <div class="doc-top">
              <strong>{{ r.title }}</strong>
              <el-tag :type="REPORT_STATUS_META[r.status]?.type || 'info'" size="small" effect="light">
                {{ REPORT_STATUS_META[r.status]?.label || r.status }}
              </el-tag>
            </div>
            <div class="doc-meta">
              <el-tag :type="r.scope_type === 'multi' ? 'primary' : 'info'" size="small" effect="plain">
                {{ r.scope_type === 'multi' ? '多公司' : '单公司' }}
              </el-tag>
              <span>{{ REPORT_TYPE_LABELS[r.report_type] || r.report_type }}</span>
              <span>·</span>
              <span>{{ formatPeriodLabel(r.period) }}</span>
              <span v-if="r.is_external_caliber" class="ext-tag">对外脱敏</span>
            </div>
            <div class="doc-companies">{{ reportCompanyTags(r).join(' / ') }}</div>
          </div>
        </div>
      </div>

      <!-- 右侧正文与审核链 -->
      <div class="surface-card report-reader-col">
        <template v-if="selectedReport">
          <div class="reader-header">
            <div>
              <h2 class="reader-title">{{ selectedReport.title }}</h2>
              <div class="reader-sub">
                <span>{{ REPORT_TYPE_LABELS[selectedReport.report_type] || selectedReport.report_type }}</span>
                <span>· 报告期 {{ formatPeriodLabel(selectedReport.period) }} ({{ selectedReport.period }})</span>
                <span>· 版本 V{{ selectedReport.version }}</span>
              </div>
              <div class="reader-company-tags">
                <el-tag :type="selectedReport.scope_type === 'multi' ? 'primary' : 'success'" size="small" effect="dark">
                  {{ selectedReport.scope_type === 'multi' ? '多公司总览对比' : '单公司专项' }}
                </el-tag>
                <el-tag
                  v-for="name in reportCompanyTags(selectedReport)"
                  :key="name"
                  size="small"
                  effect="plain"
                >
                  {{ name }}
                </el-tag>
              </div>
            </div>
            <div class="reader-actions">
              <el-button
                v-if="canSubmit && (selectedReport.status === 0 || selectedReport.status === 4)"
                type="primary"
                size="small"
                @click="actionReport(selectedReport, 'submit')"
              >
                提交审核
              </el-button>
              <el-button v-if="isCfo && selectedReport.status === 1" type="success" size="small" @click="actionReport(selectedReport, 'approve')">
                审核通过
              </el-button>
              <el-button v-if="isCfo && selectedReport.status === 1" type="danger" plain size="small" @click="rejectReport(selectedReport)">
                退回修改
              </el-button>
              <el-button v-if="isCfo && selectedReport.status === 2" type="warning" size="small" @click="actionReport(selectedReport, 'publish')">
                正式发布
              </el-button>
              <el-button size="small" @click="exportReport(selectedReport)">导出文档</el-button>
            </div>
          </div>

          <div v-if="selectedReport.is_external_caliber" class="notice-bar warning" style="margin-bottom: 14px">
            <span>对外披露口径标识：{{ (selectedReport.labels || ['非最终稿', '非实时', '已脱敏']).join(' / ') }} / AI 辅助解读，不构成投资建议</span>
          </div>

          <div class="doc-paper">{{ selectedReport.content }}</div>

          <div v-if="reviewChain.length" class="review-chain">
            <h3>审核留痕链</h3>
            <el-timeline>
              <el-timeline-item v-for="l in reviewChain" :key="l.review_id" :timestamp="l.created_at" placement="top">
                <strong>{{ l.action }}</strong>
                （{{ REPORT_STATUS_META[l.from_status]?.label || l.from_status }} → {{ REPORT_STATUS_META[l.to_status]?.label || l.to_status }}）
                <div class="section-sub">{{ l.review_note || '无附加意见' }}</div>
              </el-timeline-item>
            </el-timeline>
          </div>
        </template>
        <el-empty v-else description="请从左侧选择一份报告查看详情" />
      </div>
    </div>

    <el-dialog v-model="genDialog" title="智能生成多公司 / 单公司分析报告" width="520px">
      <el-form label-width="105px">
        <el-form-item label="分析范围">
          <el-radio-group v-model="genForm.scope_type">
            <el-radio-button value="multi">多公司总览对比报告</el-radio-button>
            <el-radio-button value="single">单公司财报专项报告</el-radio-button>
          </el-radio-group>
        </el-form-item>
        <el-form-item v-if="genForm.scope_type === 'multi'" label="覆盖上市公司">
          <el-select v-model="genForm.company_ids" multiple style="width: 100%" placeholder="选择纳入报告的上市公司">
            <el-option
              v-for="c in companyStore.companies"
              :key="c.company_id"
              :label="`${c.short_name || c.company_name} (${c.stock_code})`"
              :value="c.company_id"
            />
          </el-select>
        </el-form-item>
        <el-form-item v-else label="目标上市公司">
          <el-select v-model="genForm.company_id" style="width: 100%">
            <el-option
              v-for="c in companyStore.companies"
              :key="c.company_id"
              :label="`${c.company_name} (${c.stock_code})`"
              :value="c.company_id"
            />
          </el-select>
        </el-form-item>
        <el-form-item label="报告类型">
          <el-select v-model="genForm.report_type" style="width: 100%" @change="syncTemplateForType">
            <el-option v-for="(label, key) in allowedReportTypes" :key="key" :label="label" :value="key" />
          </el-select>
        </el-form-item>
        <el-form-item label="法定报告期">
          <el-select v-model="genForm.period" style="width: 100%" allow-create filterable>
            <el-option
              v-for="p in companyStore.availablePeriods"
              :key="p.period"
              :label="`${p.label} (${p.period})`"
              :value="p.period"
            />
          </el-select>
        </el-form-item>
        <el-form-item label="选用模板">
          <el-select v-model="genForm.template_id" style="width: 100%" placeholder="请选择匹配类型的模板">
            <el-option v-for="t in matchingTemplates" :key="t.template_id" :label="t.template_name" :value="t.template_id" />
          </el-select>
          <div v-if="matchingTemplates.length === 0" class="section-sub" style="margin-top: 4px; color: var(--amber)">
            当前报告类型暂无匹配模板，请先点击“管理报告模板”新增对应类型模板，或切换其他报告类型
          </div>
          <div
            v-else-if="genForm.report_type === 'overview' && !templates.some((t) => t.template_type === 'overview')"
            class="section-sub"
            style="margin-top: 4px"
          >
            已自动匹配多公司对标模板（benchmark）用于生成多公司总览对比报告
          </div>
        </el-form-item>
        <el-form-item label="主题备注">
          <el-input v-model="genForm.scope_desc" placeholder="如：2025年报盈利质量与现金流横向对比" />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="genDialog = false">取消</el-button>
        <el-button type="primary" :loading="generating" @click="generateReport">立即生成</el-button>
      </template>
    </el-dialog>

    <el-dialog v-model="tplDialog" title="新增报告模板（重名拒绝）" width="460px">
      <el-form label-width="100px">
        <el-form-item label="模板编码" required><el-input v-model="tplForm.template_code" placeholder="如 RTPL-MULTI-01" /></el-form-item>
        <el-form-item label="模板名称" required><el-input v-model="tplForm.template_name" /></el-form-item>
        <el-form-item label="模板类型" required>
          <el-select v-model="tplForm.template_type" style="width: 100%">
            <el-option v-for="(label, key) in allowedTemplateTypes" :key="key" :label="label" :value="key" />
          </el-select>
        </el-form-item>
        <el-form-item label="对外脱敏口径"><el-switch v-model="tplExternal" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="tplDialog = false">取消</el-button>
        <el-button type="primary" @click="saveTpl">保存模板</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue';
import { ElMessage, ElMessageBox } from 'element-plus';
import http, { unwrap } from '@/api/http';
import { useAuthStore } from '@/stores/auth';
import { useCompanyStore } from '@/stores/company';
import PageHeader from '@/components/PageHeader.vue';
import {
  REPORT_STATUS_META,
  REPORT_TYPE_LABELS,
  extractCompanyIds,
  formatPeriodLabel,
} from '@/utils/format';

const auth = useAuthStore();
const companyStore = useCompanyStore();

const isCfo = computed(() => auth.hasRole('cfo'));
const isIr = computed(() => auth.hasRole('ir'));
const canManageTemplate = computed(() => auth.hasRole('admin', 'cfo', 'ir'));
const canGenerate = computed(() => auth.hasRole('analyst', 'ir', 'cfo'));
const canSubmit = computed(() => auth.hasRole('analyst', 'ir'));

const allowedReportTypes = computed<Record<string, string>>(() => {
  if (isIr.value) {
    const res: Record<string, string> = {
      ir: REPORT_TYPE_LABELS.ir,
      benchmark: REPORT_TYPE_LABELS.benchmark,
      overview: REPORT_TYPE_LABELS.overview,
    };
    return res;
  }
  const res: Record<string, string> = {
    benchmark: REPORT_TYPE_LABELS.benchmark,
    monthly: REPORT_TYPE_LABELS.monthly,
    special: REPORT_TYPE_LABELS.special,
    ir: REPORT_TYPE_LABELS.ir,
    overview: REPORT_TYPE_LABELS.overview,
  };
  return res;
});

const allowedTemplateTypes = computed<Record<string, string>>(() => {
  if (isIr.value) {
    const res: Record<string, string> = {
      ir: REPORT_TYPE_LABELS.ir,
      benchmark: REPORT_TYPE_LABELS.benchmark,
    };
    return res;
  }
  const res: Record<string, string> = {
    benchmark: REPORT_TYPE_LABELS.benchmark,
    monthly: REPORT_TYPE_LABELS.monthly,
    special: REPORT_TYPE_LABELS.special,
    ir: REPORT_TYPE_LABELS.ir,
  };
  return res;
});

const templates = ref<Array<Record<string, any>>>([]);
const reports = ref<Array<Record<string, any>>>([]);
const selectedReport = ref<Record<string, any> | null>(null);
const generating = ref(false);
const genDialog = ref(false);
const tplDialog = ref(false);
const tplExternal = ref(false);

const genForm = reactive({
  scope_type: 'multi' as 'multi' | 'single',
  company_id: 1,
  company_ids: [] as number[],
  report_type: isIr.value ? 'ir' : 'benchmark',
  period: '2025-12',
  template_id: undefined as number | undefined,
  scope_desc: '',
});

const tplForm = reactive({
  template_code: '',
  template_name: '',
  template_type: isIr.value ? 'ir' : 'special',
  sections_config: [{ sec: '核心结论', on: true }],
});

const reviewChain = computed(() => selectedReport.value?.review_chain || selectedReport.value?.review_logs || []);

const matchingTemplates = computed(() => {
  const exact = templates.value.filter((t) => t.template_type === genForm.report_type);
  if (exact.length > 0) return exact;
  if (genForm.report_type === 'overview') {
    return templates.value.filter((t) => t.template_type === 'benchmark');
  }
  return [];
});

function reportCompanyTags(r: Record<string, any>): string[] {
  if (Array.isArray(r.company_names) && r.company_names.length > 0) return r.company_names;
  const ids = extractCompanyIds(r);
  if (ids.length > 0) {
    return ids.map((id: number) => companyStore.getCompanyShortName(id));
  }
  if (r.scope_type === 'multi') return ['多公司总览池'];
  return [companyStore.getCompanyShortName(r.company_id)];
}

function syncTemplateForType() {
  const first = matchingTemplates.value[0];
  genForm.template_id = first ? first.template_id : undefined;
}

function openGenDialog() {
  genForm.scope_type = companyStore.selectedCompanyId === null ? 'multi' : 'single';
  genForm.company_id = companyStore.effectiveCompanyId;
  genForm.company_ids = [...companyStore.allCompanyIds];
  genForm.period = companyStore.selectedPeriod;
  if (isIr.value && !['ir', 'benchmark', 'overview'].includes(genForm.report_type)) {
    genForm.report_type = 'ir';
  }
  syncTemplateForType();
  genDialog.value = true;
}

function openTplDialog() {
  tplForm.template_code = '';
  tplForm.template_name = '';
  tplForm.template_type = isIr.value ? 'ir' : 'special';
  tplExternal.value = isIr.value;
  tplDialog.value = true;
}

async function loadAll() {
  await companyStore.ensureLoaded();
  const [t, r] = await Promise.all([
    unwrap<Array<Record<string, any>>>(http.get('/report-templates')),
    unwrap<Array<Record<string, any>>>(http.get('/reports')),
  ]);
  templates.value = t;
  reports.value = r;
  syncTemplateForType();
  if (r.length) {
    const existing = selectedReport.value && r.find((x) => x.report_id === selectedReport.value!.report_id);
    selectedReport.value = existing || r[0];
  }
}

async function generateReport() {
  const selectedTpl = matchingTemplates.value.find((t) => t.template_id === genForm.template_id);
  if (!selectedTpl) {
    ElMessage.warning('当前报告类型暂无匹配模板，请先在“管理报告模板”中新增对应类型模板或切换报告类型');
    return;
  }

  const isMulti = genForm.scope_type === 'multi';
  const ids = isMulti
    ? genForm.company_ids.length
      ? genForm.company_ids
      : companyStore.allCompanyIds
    : [genForm.company_id];
  const primaryCid = ids[0] || companyStore.effectiveCompanyId;
  const submitReportType =
    genForm.report_type === 'overview' && selectedTpl.template_type === 'benchmark'
      ? 'benchmark'
      : selectedTpl.template_type || genForm.report_type;

  generating.value = true;
  try {
    const doc = await unwrap<Record<string, any>>(
      http.post('/reports/generate', {
        scope_type: genForm.scope_type,
        company_id: primaryCid,
        company_ids: ids,
        report_type: submitReportType,
        period: genForm.period,
        template_id: selectedTpl.template_id,
        scope_desc: genForm.scope_desc.trim() || undefined,
      })
    );
    ElMessage.success('智能报告草稿生成成功');
    genDialog.value = false;
    await loadAll();
    selectedReport.value = doc;
  } finally {
    generating.value = false;
  }
}

async function actionReport(row: Record<string, any>, act: 'submit' | 'approve' | 'publish') {
  const updated = await unwrap<Record<string, any>>(http.post(`/reports/${row.report_id}/${act}`, { revision: row.revision || 1 }));
  ElMessage.success('报告状态已流转');
  await loadAll();
  selectedReport.value = updated;
}

async function rejectReport(row: Record<string, any>) {
  const { value } = await ElMessageBox.prompt('退回报告必须填写审核意见：', '退回修改');
  const updated = await unwrap<Record<string, any>>(
    http.post(`/reports/${row.report_id}/reject`, { review_note: value, revision: row.revision || 1 })
  );
  ElMessage.success('已退回修改');
  await loadAll();
  selectedReport.value = updated;
}

async function exportReport(row: Record<string, any>) {
  const res = await unwrap<{ filename: string; content: string }>(http.get(`/reports/${row.report_id}/export`));
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([res.content], { type: 'text/plain;charset=utf-8' }));
  a.download = res.filename;
  a.click();
  ElMessage.success('已导出报告文件');
}

async function saveTpl() {
  await unwrap(http.post('/report-templates', { ...tplForm, is_external_caliber: tplExternal.value ? 1 : 0 }));
  ElMessage.success('模板已保存');
  tplDialog.value = false;
  await loadAll();
}

onMounted(loadAll);
</script>

<style scoped>
.report-split {
  display: grid;
  grid-template-columns: 340px 1fr;
  gap: 18px;
  align-items: start;
}
.doc-list {
  display: flex;
  flex-direction: column;
  gap: 8px;
  max-height: 640px;
  overflow-y: auto;
}
.doc-item {
  border: 1px solid var(--line);
  border-radius: 10px;
  padding: 12px 14px;
  cursor: pointer;
  transition: all 0.15s;
}
.doc-item:hover {
  border-color: var(--accent);
}
.doc-item.active {
  border-color: var(--accent);
  background: var(--accent-soft);
}
.doc-top {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  gap: 8px;
  font-size: 13.5px;
}
.doc-meta {
  margin-top: 6px;
  font-size: 12px;
  color: var(--muted);
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 6px;
}
.doc-companies {
  margin-top: 5px;
  font-size: 11.5px;
  color: var(--navy-mid);
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.ext-tag {
  color: var(--amber);
  font-weight: 600;
}
.reader-header {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: flex-start;
  gap: 12px;
  padding-bottom: 14px;
  margin-bottom: 16px;
  border-bottom: 1px solid var(--line-soft);
}
.reader-title {
  margin: 0;
  font-size: 18px;
  color: var(--ink);
}
.reader-sub {
  margin-top: 4px;
  font-size: 12.5px;
  color: var(--muted);
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.reader-company-tags {
  margin-top: 8px;
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.reader-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.doc-paper {
  white-space: pre-wrap;
  background: #F8FAFC;
  border: 1px solid var(--line);
  border-radius: 10px;
  padding: 18px 20px;
  line-height: 1.8;
  color: var(--ink);
  font-size: 14px;
}
.review-chain {
  margin-top: 20px;
  padding-top: 16px;
  border-top: 1px dashed var(--line);
}
.review-chain h3 {
  margin: 0 0 12px;
  font-size: 14px;
  color: var(--ink);
}
@media (max-width: 960px) {
  .report-split {
    grid-template-columns: 1fr;
  }
}
</style>
