<template>
  <div class="page-wrap">
    <PageHeader
      title="多公司智能财务问答"
      subtitle="支持全部上市公司总览对比（Multi）与单公司深度问答（Single）；所有结论附带真实财报引用溯源，支持离线规则引擎降级"
      code="P-11"
    >
      <template #actions>
        <el-checkbox v-model="simulateOffline" border size="small">模拟离线降级（规则引擎）</el-checkbox>
        <el-button type="primary" @click="openNewSessionDialog">新建问答会话</el-button>
      </template>
    </PageHeader>

    <div class="qa-workspace">
      <!-- 左侧历史会话 -->
      <div class="surface-card compact qa-sessions">
        <div class="section-head" style="margin-bottom: 10px">
          <h2>历史会话 ({{ sessions.length }})</h2>
        </div>
        <div class="session-list">
          <div
            v-for="s in sessions"
            :key="s.session_id"
            class="session-item"
            :class="{ active: activeSessionId === s.session_id }"
            @click="selectSession(s.session_id)"
          >
            <div class="sess-top">
              <strong>{{ s.title }}</strong>
              <el-tag :type="s.scope_type === 'multi' ? 'primary' : 'success'" size="small" effect="light">
                {{ s.scope_type === 'multi' ? '多公司' : '单公司' }}
              </el-tag>
            </div>
            <span>{{ formatPeriodLabel(s.period) }} · {{ sessionCompanySummary(s) }}</span>
          </div>
          <el-empty v-if="sessions.length === 0" :image-size="56" description="暂无会话，点击新建或直接提问" />
        </div>
      </div>

      <!-- 右侧对话主区 -->
      <div class="surface-card qa-main">
        <!-- 当前会话上下文栏 -->
        <div v-if="activeSession" class="session-context-bar">
          <div class="scb-left">
            <el-tag :type="activeSession.scope_type === 'multi' ? 'primary' : 'success'" size="small" effect="dark">
              {{ activeSession.scope_type === 'multi' ? '多公司总览对比模式' : '单公司深度问答模式' }}
            </el-tag>
            <strong>{{ activeSession.title }}</strong>
            <span class="section-sub">报告期：{{ formatPeriodLabel(activeSession.period) }}</span>
          </div>
          <span class="section-sub">覆盖：{{ sessionCompanySummary(activeSession) }}</span>
        </div>

        <div class="qa-prompts">
          <span class="section-sub">快捷提问：</span>
          <el-button
            v-for="p in quickPrompts"
            :key="p.label"
            size="small"
            round
            @click="question = p.text"
          >
            {{ p.label }}
          </el-button>
          <el-button
            size="small"
            round
            type="danger"
            plain
            @click="question = 'SELECT * FROM sys_user; DROP TABLE fin_statement;'"
          >
            安全测试：拦截原始 SQL
          </el-button>
        </div>

        <div class="chat-stream" v-loading="loading">
          <el-empty
            v-if="messages.length === 0"
            description="在下方输入多公司对比或单公司财报分析问题，系统将基于真实公开财报给出带引用溯源的解读"
          />
          <div v-for="m in messages" :key="m.msg_id" class="turn-block">
            <div class="user-msg">
              <div class="user-bubble">{{ m.question_text }}</div>
              <small>{{ m.created_at }}</small>
            </div>
            <div class="ai-msg">
              <div class="ai-head">
                <div style="display: flex; align-items: center; gap: 8px">
                  <span class="ai-avatar">AI</span>
                  <strong>多公司财务分析智能体</strong>
                </div>
                <el-tag :type="m.exec_mode === 'rule_engine' ? 'warning' : 'success'" size="small" effect="light">
                  {{ m.exec_mode === 'rule_engine' ? '离线规则引擎' : `模型：${m.actual_model || 'LLM'}` }}
                </el-tag>
              </div>

              <div class="ai-body">{{ m.answer_text }}</div>

              <div v-if="hasChart(m.chart_data)" class="qa-chart-box">
                <EChartBox :option="buildChartOption(m.chart_data)" :height="220" />
              </div>

              <div v-if="m.calc_process" class="calc-strip">
                <span class="section-sub">计算轨迹：</span>
                <code class="mono-chip">{{ formatCalcProcess(m.calc_process) }}</code>
              </div>

              <div class="ai-foot">
                <div class="cites">
                  <el-button
                    v-for="(c, idx) in m.citations || []"
                    :key="idx"
                    size="small"
                    :type="c.type === 'knowledge' ? 'info' : 'primary'"
                    plain
                    @click="openCitation(c)"
                  >
                    <template v-if="c.type === 'knowledge'">
                      知识库 · {{ c.doc_title }} {{ c.version || '' }}
                    </template>
                    <template v-else>
                      引用 {{ c.ref || `[${idx + 1}]` }} · {{ c.company_name || c.short_name || '' }} {{ c.stmt }} {{ formatPeriodLabel(c.period) }} {{ c.version }}
                    </template>
                  </el-button>
                </div>
                <div class="ai-ops">
                  <el-button size="small" link type="primary" @click="router.push('/p-13')">纳入报告</el-button>
                  <el-button size="small" link type="warning" @click="openFeedback(m)">评价反馈</el-button>
                </div>
              </div>
            </div>
          </div>
        </div>

        <div class="composer">
          <el-input
            v-model="question"
            type="textarea"
            :rows="2"
            resize="none"
            placeholder="输入多公司财务对比或单公司分析问题（Ctrl+Enter 发送；严禁原始 SQL 与写操作）..."
            @keyup.ctrl.enter="sendQuestion"
          />
          <el-button type="primary" :loading="sending" @click="sendQuestion">发送提问</el-button>
        </div>
      </div>
    </div>

    <!-- 新建会话配置弹窗 -->
    <el-dialog v-model="newSessDialog" title="新建智能问答会话" width="490px">
      <el-form label-width="105px">
        <el-form-item label="问答视角">
          <el-radio-group v-model="newSessForm.scope_type">
            <el-radio-button value="multi">多公司总览对比</el-radio-button>
            <el-radio-button value="single">单公司深度问答</el-radio-button>
          </el-radio-group>
        </el-form-item>
        <el-form-item v-if="newSessForm.scope_type === 'multi'" label="覆盖上市公司">
          <el-select v-model="newSessForm.company_ids" multiple style="width: 100%" placeholder="默认覆盖全部观察公司">
            <el-option
              v-for="c in companyStore.companies"
              :key="c.company_id"
              :label="`${c.short_name || c.company_name} (${c.stock_code})`"
              :value="c.company_id"
            />
          </el-select>
        </el-form-item>
        <el-form-item v-else label="目标上市公司">
          <el-select v-model="newSessForm.company_id" style="width: 100%">
            <el-option
              v-for="c in companyStore.companies"
              :key="c.company_id"
              :label="`${c.company_name} (${c.stock_code})`"
              :value="c.company_id"
            />
          </el-select>
        </el-form-item>
        <el-form-item label="基准报告期">
          <el-select v-model="newSessForm.period" style="width: 100%">
            <el-option
              v-for="p in companyStore.availablePeriods"
              :key="p.period"
              :label="`${p.label} (${p.period})`"
              :value="p.period"
            />
          </el-select>
        </el-form-item>
        <el-form-item label="会话标题">
          <el-input v-model="newSessForm.title" placeholder="留空将自动命名" />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="newSessDialog = false">取消</el-button>
        <el-button type="primary" @click="createSessionFromDialog">创建会话</el-button>
      </template>
    </el-dialog>

    <!-- 引用溯源抽屉 -->
    <el-drawer v-model="citeDrawer" title="真实财报数据引用溯源" size="460px">
      <template v-if="activeCite">
        <el-descriptions v-if="activeCite.type === 'knowledge'" :column="1" border>
          <el-descriptions-item label="引用类型">领域知识库 (RAG)</el-descriptions-item>
          <el-descriptions-item label="文档标题">{{ activeCite.doc_title }}</el-descriptions-item>
          <el-descriptions-item label="知识库版本">{{ activeCite.version || '—' }}</el-descriptions-item>
          <el-descriptions-item label="片段编号">#{{ activeCite.chunk ?? 0 }}</el-descriptions-item>
          <el-descriptions-item label="命中摘录">{{ activeCite.excerpt || '—' }}</el-descriptions-item>
        </el-descriptions>
        <el-descriptions v-else :column="1" border>
          <el-descriptions-item label="引用标记">{{ activeCite.ref || '[1]' }}</el-descriptions-item>
          <el-descriptions-item label="上市公司">
            {{ activeCite.company_name || activeCite.short_name || companyStore.getCompanyLabel(activeCite.company_id) }}
          </el-descriptions-item>
          <el-descriptions-item label="来源报表">{{ activeCite.stmt || '—' }}</el-descriptions-item>
          <el-descriptions-item label="法定报告期">{{ formatPeriodLabel(activeCite.period) }} ({{ activeCite.period || '—' }})</el-descriptions-item>
          <el-descriptions-item label="口径版本">{{ activeCite.version || '—' }}</el-descriptions-item>
          <el-descriptions-item label="公开来源">{{ activeCite.source_name || '交易所公开年报/季报' }}</el-descriptions-item>
          <el-descriptions-item label="关联科目">
            {{ (activeCite.accounts || activeCite.account_codes || []).join('、') || '全表生效口径' }}
          </el-descriptions-item>
        </el-descriptions>
      </template>
      <div style="margin-top: 18px">
        <el-button type="primary" @click="jumpCitation">
          {{ activeCite?.type === 'knowledge' ? '前往知识库管理核对 →' : '前往报表解析页核对原始明细 →' }}
        </el-button>
      </div>
    </el-drawer>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue';
import { useRouter } from 'vue-router';
import { ElMessage, ElMessageBox } from 'element-plus';
import type { EChartsOption } from 'echarts';
import http, { unwrap } from '@/api/http';
import { useCompanyStore } from '@/stores/company';
import EChartBox from '@/components/EChartBox.vue';
import PageHeader from '@/components/PageHeader.vue';
import { COMPANY_COLORS, extractCompanyIds, formatCalcProcess, formatPeriodLabel } from '@/utils/format';

const router = useRouter();
const companyStore = useCompanyStore();

const loading = ref(false);
const sending = ref(false);
const sessions = ref<Array<Record<string, any>>>([]);
const messages = ref<Array<Record<string, any>>>([]);
const activeSessionId = ref<number | null>(null);
const question = ref('');
const simulateOffline = ref(false);
const citeDrawer = ref(false);
const activeCite = ref<Record<string, any> | null>(null);
const newSessDialog = ref(false);

const newSessForm = reactive({
  scope_type: 'multi' as 'multi' | 'single',
  company_id: 1,
  company_ids: [] as number[],
  period: '2025-12',
  title: '',
});

const activeSession = computed(() => sessions.value.find((s) => s.session_id === activeSessionId.value) || null);

const quickPrompts = computed(() => {
  const isSingle = activeSession.value?.scope_type === 'single';
  if (isSingle) {
    const cname = companyStore.getCompanyShortName(activeSession.value?.company_id || companyStore.effectiveCompanyId);
    const plabel = formatPeriodLabel(activeSession.value?.period || companyStore.selectedPeriod);
    return [
      { label: `${cname}核心盈利与ROE分析`, text: `分析${cname}${plabel}的毛利率、净利率与ROE表现` },
      { label: `${cname}现金流与负债风险`, text: `评估${cname}${plabel}经营现金流与资产负债率水平` },
    ];
  }
  return [
    {
      label: '对比宁德/比亚迪/茅台毛利率与ROE',
      text: '对比宁德时代、比亚迪与贵州茅台2025年报毛利率和ROE',
    },
    {
      label: '哪家资产负债率最高及原因',
      text: '分析5家公司中哪家资产负债率最高及原因',
    },
    {
      label: '对比5家经营现金流与净利润匹配度',
      text: '对比5家公司2025年经营现金流与净利润匹配度',
    },
  ];
});

function sessionCompanySummary(s: Record<string, any>): string {
  if (s.scope_type === 'multi') {
    const ids = extractCompanyIds(s);
    if (ids.length === 0) return '全部观察公司';
    const names = ids.slice(0, 3).map((id) => companyStore.getCompanyShortName(id));
    return ids.length > 3 ? `${names.join('、')} 等${ids.length}家` : names.join('、');
  }
  return companyStore.getCompanyShortName(s.company_id);
}

function hasChart(chart: unknown): boolean {
  if (!chart || typeof chart !== 'object') return false;
  const c = chart as { labels?: unknown; values?: unknown; series?: unknown };
  return (
    Array.isArray(c.labels) &&
    c.labels.length > 0 &&
    (Array.isArray(c.values) || (Array.isArray(c.series) && c.series.length > 0))
  );
}

function buildChartOption(chart: Record<string, any>): EChartsOption {
  const unit = chart.unit || '';
  if (Array.isArray(chart.series) && chart.series.length > 0) {
    return {
      tooltip: { trigger: 'axis' },
      legend: { bottom: 0 },
      grid: { left: 52, right: 20, top: 20, bottom: 38 },
      xAxis: { type: 'category', data: chart.labels },
      yAxis: { type: 'value', axisLabel: { formatter: unit ? `{value}${unit}` : '{value}' } },
      series: chart.series.map((s: any, idx: number) => ({
        name: s.name || `系列${idx + 1}`,
        type: chart.type || 'bar',
        barMaxWidth: 28,
        smooth: true,
        data: s.values || s.data || [],
        itemStyle: { color: COMPANY_COLORS[idx % COMPANY_COLORS.length], borderRadius: [4, 4, 0, 0] },
      })),
    };
  }
  return {
    tooltip: { trigger: 'axis' },
    grid: { left: 52, right: 20, top: 18, bottom: 28 },
    xAxis: { type: 'category', data: chart.labels },
    yAxis: { type: 'value', axisLabel: { formatter: unit ? `{value}${unit}` : '{value}' } },
    series: [
      {
        type: chart.type || (chart.labels.length > 5 ? 'line' : 'bar'),
        barMaxWidth: 38,
        smooth: true,
        data: chart.values,
        itemStyle: { color: '#2563EB', borderRadius: [5, 5, 0, 0] },
      },
    ],
  };
}

async function loadSessions() {
  await companyStore.ensureLoaded();
  sessions.value = await unwrap<Array<Record<string, any>>>(http.get('/qa-sessions'));
  if (sessions.value.length) {
    activeSessionId.value = sessions.value[0].session_id;
    await loadMessages();
  } else {
    activeSessionId.value = null;
    messages.value = [];
  }
}

async function selectSession(id: number) {
  activeSessionId.value = id;
  await loadMessages();
}

async function loadMessages() {
  if (!activeSessionId.value) return;
  loading.value = true;
  try {
    messages.value = await unwrap<Array<Record<string, any>>>(
      http.get(`/qa-sessions/${activeSessionId.value}/messages`)
    );
  } finally {
    loading.value = false;
  }
}

function openNewSessionDialog() {
  newSessForm.scope_type = companyStore.selectedCompanyId === null ? 'multi' : 'single';
  newSessForm.company_id = companyStore.effectiveCompanyId;
  newSessForm.company_ids = [...companyStore.allCompanyIds];
  newSessForm.period = companyStore.selectedPeriod;
  newSessForm.title = '';
  newSessDialog.value = true;
}

async function createSession(opts: {
  scope_type: 'multi' | 'single';
  company_id?: number;
  company_ids?: number[];
  period: string;
  title?: string;
  silent?: boolean;
}) {
  const isMulti = opts.scope_type === 'multi';
  const ids = isMulti
    ? opts.company_ids?.length
      ? opts.company_ids
      : companyStore.allCompanyIds
    : [opts.company_id || companyStore.effectiveCompanyId];
  const cid = ids[0] || companyStore.effectiveCompanyId;
  const defaultTitle = isMulti
    ? `多公司对比问答 · ${formatPeriodLabel(opts.period)}`
    : `${companyStore.getCompanyShortName(cid)} 深度问答 · ${formatPeriodLabel(opts.period)}`;

  const s = await unwrap<Record<string, any>>(
    http.post('/qa-sessions', {
      scope_type: opts.scope_type,
      company_id: cid,
      company_ids: ids,
      period: opts.period,
      title: opts.title?.trim() || defaultTitle,
    })
  );
  sessions.value.unshift(s);
  activeSessionId.value = s.session_id;
  messages.value = [];
  if (!opts.silent) {
    ElMessage.success('已创建新问答会话（上下文隔离）');
  }
  return s.session_id as number;
}

async function createSessionFromDialog() {
  await createSession({
    scope_type: newSessForm.scope_type,
    company_id: newSessForm.company_id,
    company_ids: newSessForm.company_ids,
    period: newSessForm.period,
    title: newSessForm.title,
  });
  newSessDialog.value = false;
}

async function sendQuestion() {
  if (!question.value.trim()) return ElMessage.warning('请输入财务分析问题');
  sending.value = true;
  try {
    if (!activeSessionId.value) {
      await createSession({
        scope_type: companyStore.selectedCompanyId === null ? 'multi' : 'single',
        company_id: companyStore.effectiveCompanyId,
        company_ids: companyStore.allCompanyIds,
        period: companyStore.selectedPeriod,
        silent: true,
      });
    }
    const res = await unwrap<Record<string, any>>(
      http.post(`/qa-sessions/${activeSessionId.value}/messages`, {
        question_text: question.value.trim(),
        idempotency_key: `qa-${Date.now()}`,
        simulate_offline: simulateOffline.value,
      })
    );
    if (res.exec_mode === 'rule_engine') {
      ElMessage.warning('大模型不可用，已自动降级至本地规则引擎返回带真实财报引用结果');
    }
    question.value = '';
    await loadMessages();
  } catch {
    // Expected domain errors (e.g. 403 SQL injection interception) are already surfaced by HTTP interceptor
  } finally {
    sending.value = false;
  }
}

function openCitation(c: Record<string, any>) {
  activeCite.value = c;
  citeDrawer.value = true;
}

function jumpCitation() {
  if (activeCite.value?.type === 'knowledge') {
    router.push('/p-06');
  } else {
    if (activeCite.value?.company_id) {
      companyStore.setCompany(Number(activeCite.value.company_id));
    }
    router.push('/p-08');
  }
}

async function openFeedback(m: Record<string, any>) {
  const { value } = await ElMessageBox.prompt(
    `填写对回答 ${m.msg_code} 的反馈（关联版本 ${m.agent_version}）：`,
    '问答反馈与审计',
    { inputValue: '多公司真实财报数据引用准确，计算口径清晰' }
  );
  await unwrap(http.post(`/qa-messages/${m.msg_id}/feedback`, { feedback_score: '满意', feedback_note: value }));
  ElMessage.success('反馈已归档');
  await loadMessages();
}

onMounted(loadSessions);
</script>

<style scoped>
.qa-workspace {
  display: grid;
  grid-template-columns: 280px 1fr;
  gap: 18px;
  align-items: start;
}
.session-list {
  display: flex;
  flex-direction: column;
  gap: 8px;
  max-height: 600px;
  overflow-y: auto;
}
.session-item {
  border: 1px solid var(--line);
  border-radius: 9px;
  padding: 10px 12px;
  cursor: pointer;
  transition: all 0.15s;
}
.session-item:hover,
.session-item.active {
  border-color: var(--accent);
  background: var(--accent-soft);
}
.sess-top {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  gap: 6px;
}
.session-item strong {
  display: block;
  font-size: 13px;
  color: var(--ink);
}
.session-item span {
  display: block;
  margin-top: 4px;
  font-size: 11.5px;
  color: var(--muted);
}
.qa-main {
  display: flex;
  flex-direction: column;
  gap: 12px;
}
.session-context-bar {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 8px;
  padding: 9px 12px;
  background: #F8FAFC;
  border: 1px solid var(--line);
  border-radius: 9px;
  font-size: 13px;
}
.scb-left {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
}
.qa-prompts {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  padding-bottom: 12px;
  border-bottom: 1px solid var(--line-soft);
}
.chat-stream {
  display: flex;
  flex-direction: column;
  gap: 18px;
  min-height: 320px;
  max-height: 520px;
  overflow-y: auto;
  padding-right: 4px;
}
.turn-block {
  display: flex;
  flex-direction: column;
  gap: 10px;
}
.user-msg {
  display: flex;
  flex-direction: column;
  align-items: flex-end;
  gap: 4px;
}
.user-bubble {
  background: var(--navy);
  color: #FFFFFF;
  padding: 10px 15px;
  border-radius: 12px 12px 2px 12px;
  max-width: 82%;
  font-size: 14px;
}
.user-msg small {
  font-size: 11px;
  color: var(--muted);
}
.ai-msg {
  background: #F8FAFC;
  border: 1px solid var(--line);
  border-radius: 12px;
  padding: 14px 16px;
}
.ai-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 10px;
}
.ai-avatar {
  width: 24px;
  height: 24px;
  border-radius: 6px;
  background: var(--accent);
  color: #fff;
  font-size: 11px;
  font-weight: 700;
  display: grid;
  place-items: center;
}
.ai-body {
  font-size: 14px;
  line-height: 1.75;
  color: var(--ink);
  margin-bottom: 10px;
  white-space: pre-wrap;
}
.qa-chart-box {
  background: #FFFFFF;
  border: 1px solid var(--line-soft);
  border-radius: 8px;
  padding: 8px;
  margin-bottom: 10px;
}
.calc-strip {
  margin-bottom: 10px;
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 6px;
}
.ai-foot {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 8px;
  padding-top: 10px;
  border-top: 1px solid var(--line);
}
.cites,
.ai-ops {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.composer {
  display: flex;
  gap: 10px;
  padding-top: 12px;
  border-top: 1px solid var(--line);
}
@media (max-width: 900px) {
  .qa-workspace {
    grid-template-columns: 1fr;
  }
}
</style>
