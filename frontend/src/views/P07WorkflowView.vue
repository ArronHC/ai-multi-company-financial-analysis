<template>
  <div class="page-wrap">
    <PageHeader
      title="工作流编排与执行监控"
      subtitle="可视化编排多智能体有向无环图（DAG），服务端强制环路检测并记录逐节点运行轨迹"
      code="P-07"
    >
      <template #actions>
        <el-button type="primary" @click="router.push('/p-11')">进入财务问答工作台</el-button>
      </template>
    </PageHeader>

    <div class="surface-card">
      <el-tabs v-model="activeTab" class="clean-tabs">
        <el-tab-pane v-if="canViewWorkflows" label="DAG 工作流编排" name="dag">
          <div class="pipeline-bar" v-if="currentNodes.length">
            <template v-for="(n, idx) in currentNodes" :key="n.id">
              <div class="node-card">
                <span class="node-id">{{ n.id }}</span>
                <strong>{{ n.name }}</strong>
              </div>
              <span v-if="idx < currentNodes.length - 1" class="node-arrow">→</span>
            </template>
          </div>

          <el-form label-width="110px" style="max-width: 680px; margin-top: 18px">
            <el-form-item label="选择工作流">
              <el-select v-model="selectedWfId" style="width: 100%" @change="onSelectWf">
                <el-option v-for="w in workflows" :key="w.workflow_id" :label="`${w.workflow_name} (${w.workflow_code})`" :value="w.workflow_id" />
              </el-select>
            </el-form-item>
            <el-form-item label="工作流名称">
              <el-input v-model="wfForm.workflow_name" :disabled="!canEditWorkflows" />
            </el-form-item>
            <el-form-item label="节点依赖关系">
              <el-input v-model="edgesText" :disabled="!canEditWorkflows" placeholder="格式：n1>n2,n2>n3,n3>n4,n4>n5" />
              <div class="section-sub" style="margin-top: 4px">
                保存时由服务端执行 DFS 环路检测；若构造循环依赖（如 n3&gt;n1）将自动拒绝保存
              </div>
            </el-form-item>
            <el-form-item v-if="canEditWorkflows">
              <el-button type="primary" @click="saveWorkflow">校验无环并保存</el-button>
              <el-button type="success" @click="runWorkflow(true)">试运行 (Dry-Run)</el-button>
              <el-button type="warning" plain @click="edgesText = 'n1>n2,n2>n3,n3>n1'">填充环路样例</el-button>
            </el-form-item>
          </el-form>
        </el-tab-pane>

        <el-tab-pane v-if="canViewTasks" :label="`节点执行日志与回放 (${taskTotal})`" name="tasks">
          <div class="toolbar-row">
            <el-select v-model="taskStatusFilter" clearable placeholder="按状态筛选" style="width: 150px" @change="onTaskFilter">
              <el-option label="执行成功" :value="2" />
              <el-option label="运行中" :value="1" />
              <el-option label="执行失败" :value="3" />
            </el-select>
            <el-button size="small" @click="loadTasks">刷新日志</el-button>
          </div>
          <el-table :data="tasks" size="small">
            <el-table-column prop="task_no" label="任务编号" width="165">
              <template #default="{ row }"><span class="mono-chip">{{ row.task_no }}</span></template>
            </el-table-column>
            <el-table-column prop="node_id" label="节点" width="80" />
            <el-table-column prop="input_summary" label="输入摘要" min-width="200" show-overflow-tooltip />
            <el-table-column prop="output_summary" label="输出摘要" min-width="200" show-overflow-tooltip />
            <el-table-column prop="actual_model" label="执行模型" width="130" />
            <el-table-column prop="elapsed_ms" label="耗时(ms)" width="95" align="right" />
            <el-table-column label="操作" width="90" fixed="right">
              <template #default="{ row }">
                <el-button size="small" link type="primary" @click="openReplay(row)">回放</el-button>
              </template>
            </el-table-column>
          </el-table>
          <div style="display: flex; justify-content: flex-end; margin-top: 14px">
            <el-pagination
              v-model:current-page="taskPage"
              v-model:page-size="taskPageSize"
              :total="taskTotal"
              :page-sizes="[10, 20, 50]"
              layout="total, sizes, prev, pager, next"
              size="small"
              @current-change="loadTasks"
              @size-change="onTaskFilter"
            />
          </div>
        </el-tab-pane>

        <el-tab-pane label="工作流速查问答" name="quickqa">
          <div style="display: flex; gap: 10px; max-width: 760px">
            <el-input v-model="quickQuestion" placeholder="例如：对比宁德时代、比亚迪与贵州茅台2025年报毛利率和ROE" />
            <el-button type="primary" :loading="asking" @click="quickAsk">执行查询</el-button>
          </div>
          <div v-if="quickAnswer" class="notice-bar" style="margin-top: 16px; flex-direction: column; align-items: flex-start">
            <div style="white-space: pre-wrap"><strong>智能体回答：</strong>{{ quickAnswer.answer_text }}</div>
            <div class="section-sub">计算过程：{{ formatCalcProcess(quickAnswer.calc_process) || '—' }} · 模式：{{ quickAnswer.exec_mode }}</div>
          </div>
        </el-tab-pane>
      </el-tabs>
    </div>

    <el-drawer v-model="replayDrawer" title="节点任务执行回放" size="480px">
      <el-descriptions v-if="replayRow" :column="1" border>
        <el-descriptions-item label="任务编号">{{ replayRow.task_no }}</el-descriptions-item>
        <el-descriptions-item label="执行模型 / 模式">{{ replayRow.actual_model }} ({{ replayRow.exec_mode }})</el-descriptions-item>
        <el-descriptions-item label="输入摘要">{{ replayRow.input_summary }}</el-descriptions-item>
        <el-descriptions-item label="输出摘要">{{ replayRow.output_summary }}</el-descriptions-item>
        <el-descriptions-item label="耗时 / Token">{{ replayRow.elapsed_ms }} ms / {{ replayRow.cost_tokens }}</el-descriptions-item>
        <el-descriptions-item label="执行轨迹">
          <pre style="margin: 0; white-space: pre-wrap; font-size: 12px">{{ JSON.stringify(replayRow.trace_log, null, 2) }}</pre>
        </el-descriptions-item>
      </el-descriptions>
    </el-drawer>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue';
import { useRouter } from 'vue-router';
import { ElMessage } from 'element-plus';
import http, { unwrap, type PageResult } from '@/api/http';
import { useAuthStore } from '@/stores/auth';
import { useCompanyStore } from '@/stores/company';
import PageHeader from '@/components/PageHeader.vue';
import { formatCalcProcess } from '@/utils/format';

const router = useRouter();
const auth = useAuthStore();
const companyStore = useCompanyStore();
const canViewWorkflows = computed(() => auth.hasRole('analyst', 'admin', 'cfo'));
const canEditWorkflows = computed(() => auth.hasRole('analyst', 'admin'));
const canViewTasks = computed(() => auth.hasRole('analyst', 'admin', 'auditor'));

const activeTab = ref(auth.hasRole('analyst', 'admin', 'cfo') ? 'dag' : 'tasks');
const workflows = ref<Array<Record<string, any>>>([]);
const tasks = ref<Array<Record<string, any>>>([]);
const taskTotal = ref(0);
const taskPage = ref(1);
const taskPageSize = ref(20);
const selectedWfId = ref<number>(1);
const taskStatusFilter = ref<number | undefined>(undefined);
const edgesText = ref('n1>n2,n2>n3,n3>n4,n4>n5');
const wfForm = reactive({ workflow_code: 'WF-PUBLIC-CLOSE', workflow_name: '多上市公司公开财报分析闭环', trigger_mode: 'on_statement_active', revision: 1 });

const quickQuestion = ref('对比宁德时代、比亚迪与贵州茅台2025年报毛利率和ROE');
const asking = ref(false);
const quickAnswer = ref<Record<string, any> | null>(null);
const replayDrawer = ref(false);
const replayRow = ref<Record<string, any> | null>(null);

const currentNodes = computed(() => workflows.value.find((w) => w.workflow_id === selectedWfId.value)?.dag_nodes || []);

async function loadAll() {
  if (canViewWorkflows.value) {
    workflows.value = await unwrap<Array<Record<string, any>>>(http.get('/workflows'));
    if (workflows.value.length) {
      selectedWfId.value = workflows.value[0].workflow_id;
      onSelectWf();
    }
  }
  if (canViewTasks.value) {
    await loadTasks();
  }
}

function onSelectWf() {
  const wf = workflows.value.find((w) => w.workflow_id === selectedWfId.value);
  if (!wf) return;
  wfForm.workflow_code = wf.workflow_code;
  wfForm.workflow_name = wf.workflow_name;
  wfForm.trigger_mode = wf.trigger_mode;
  wfForm.revision = wf.revision || 1;
  edgesText.value = (wf.dag_edges || []).map((e: string[]) => `${e[0]}>${e[1]}`).join(',');
}

function onTaskFilter() {
  taskPage.value = 1;
  loadTasks();
}

async function loadTasks() {
  const res = await unwrap<PageResult<Record<string, any>>>(
    http.get('/agent-tasks', { params: { status: taskStatusFilter.value, page: taskPage.value, page_size: taskPageSize.value } })
  );
  tasks.value = res.items;
  taskTotal.value = res.total;
}

async function saveWorkflow() {
  const edges = edgesText.value
    .split(/[,，]/)
    .map((s) => s.trim())
    .filter(Boolean)
    .map((s) => s.split('>').map((x) => x.trim()));
  await unwrap(http.post('/workflows', { ...wfForm, dag_nodes: currentNodes.value, dag_edges: edges }));
  ElMessage.success('DAG 无环校验通过，工作流已保存');
  await loadAll();
}

async function runWorkflow(isDryRun: boolean) {
  await companyStore.ensureLoaded();
  const res = await unwrap<{ run_no: string; exec_mode: string; tasks: Array<unknown> }>(
    http.post(`/workflows/${selectedWfId.value}/runs`, {
      is_dry_run: isDryRun,
      company_id: companyStore.effectiveCompanyId,
      period: companyStore.selectedPeriod,
    })
  );
  ElMessage.success(`运行完成 ${res.run_no}（共 ${res.tasks.length} 个节点）`);
  if (canViewTasks.value) await loadTasks();
}

function openReplay(row: Record<string, any>) {
  replayRow.value = row;
  replayDrawer.value = true;
}

async function quickAsk() {
  if (!quickQuestion.value.trim()) return;
  asking.value = true;
  try {
    await companyStore.ensureLoaded();
    const isMulti = companyStore.selectedCompanyId === null;
    const sess = await unwrap<{ session_id: number }>(
      http.post('/qa-sessions', {
        scope_type: isMulti ? 'multi' : 'single',
        company_id: companyStore.effectiveCompanyId,
        company_ids: isMulti ? companyStore.allCompanyIds : [companyStore.effectiveCompanyId],
        period: companyStore.selectedPeriod,
        title: '工作流速查',
      })
    );
    quickAnswer.value = await unwrap<Record<string, any>>(
      http.post(`/qa-sessions/${sess.session_id}/messages`, { question_text: quickQuestion.value })
    );
  } finally {
    asking.value = false;
  }
}

onMounted(loadAll);
</script>

<style scoped>
.pipeline-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 10px;
  padding: 16px;
  background: #F8FAFC;
  border: 1px solid var(--line);
  border-radius: 10px;
}
.node-card {
  background: #FFFFFF;
  border: 1px solid #BFDBFE;
  border-radius: 8px;
  padding: 8px 14px;
  display: flex;
  align-items: center;
  gap: 8px;
}
.node-id {
  font: 700 11px/1 ui-monospace, Consolas, monospace;
  background: var(--navy);
  color: #FFFFFF;
  padding: 3px 6px;
  border-radius: 4px;
}
.node-arrow {
  color: var(--accent);
  font-weight: 700;
}
</style>
