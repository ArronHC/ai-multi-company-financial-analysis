<template>
  <div class="page-wrap">
    <PageHeader
      title="智能体与大模型配置"
      subtitle="统一管理 AI 智能体注册、提示词版本、RAG 领域知识库及主备大模型离线降级策略"
      code="P-06"
    >
      <template #actions>
        <el-button v-if="isAdmin" type="primary" @click="agentDialog = true">注册新智能体</el-button>
      </template>
    </PageHeader>

    <div class="surface-card">
      <el-tabs v-model="activeTab" class="clean-tabs">
        <el-tab-pane :label="`AI 智能体目录 (${agents.length})`" name="agents">
          <el-table :data="agents" v-loading="loading">
            <el-table-column prop="agent_name" label="智能体名称" width="160">
              <template #default="{ row }">
                <div style="font-weight: 600">{{ row.agent_name }}</div>
                <div class="section-sub">{{ row.agent_code }}</div>
              </template>
            </el-table-column>
            <el-table-column label="业务类型" width="110">
              <template #default="{ row }">
                <el-tag size="small" effect="plain">{{ AGENT_TYPE_LABELS[row.agent_type] || row.agent_type }}</el-tag>
              </template>
            </el-table-column>
            <el-table-column prop="model_name" label="绑定模型" width="140" />
            <el-table-column prop="prompt_version" label="提示词版本" width="105">
              <template #default="{ row }"><span class="mono-chip">{{ row.prompt_version }}</span></template>
            </el-table-column>
            <el-table-column prop="prompt_tpl" label="系统提示词摘要" min-width="240" show-overflow-tooltip />
            <el-table-column label="状态" width="90">
              <template #default="{ row }">
                <el-tag :type="row.status === 1 ? 'success' : 'info'" size="small">{{ row.status === 1 ? '启用' : '停用' }}</el-tag>
              </template>
            </el-table-column>
            <el-table-column v-if="isAdmin" label="操作" width="190" fixed="right">
              <template #default="{ row }">
                <el-button size="small" link type="primary" @click="openPromptEdit(row)">更新提示词</el-button>
                <el-button size="small" link :type="row.status === 1 ? 'danger' : 'success'" @click="toggleAgent(row)">
                  {{ row.status === 1 ? '停用' : '启用' }}
                </el-button>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>

        <el-tab-pane v-if="canViewKbAndLlm" :label="`领域知识库 RAG (${kbs.length})`" name="kb">
          <div class="toolbar-row">
            <span class="section-sub">文档更新后须执行“重建索引”方可被财务问答智能体检索引用</span>
            <el-button v-if="isAdmin" size="small" type="primary" @click="kbDialog = true">新增知识文档</el-button>
          </div>
          <el-table :data="kbs" size="small">
            <el-table-column prop="kb_code" label="编码" width="115">
              <template #default="{ row }"><span class="mono-chip">{{ row.kb_code }}</span></template>
            </el-table-column>
            <el-table-column prop="kb_name" label="知识库名称" width="190" />
            <el-table-column prop="doc_title" label="文档标题" min-width="210" />
            <el-table-column prop="top_k" label="Top-K" width="80" align="center" />
            <el-table-column label="索引状态" width="100">
              <template #default="{ row }">
                <el-tag :type="row.index_status === 1 ? 'success' : 'warning'" size="small">{{ row.index_status === 1 ? '已生效' : '待索引' }}</el-tag>
              </template>
            </el-table-column>
            <el-table-column v-if="isAdmin" label="操作" width="140">
              <template #default="{ row }">
                <el-button size="small" type="primary" link @click="reindexKb(row)">重建索引并生效</el-button>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>

        <el-tab-pane v-if="canViewKbAndLlm" :label="`大模型与离线降级 (${llms.length})`" name="llm">
          <div class="toolbar-row">
            <span class="section-sub">API 密钥全程掩码展示；主模型超时自动切备用，全离线自动降级为本地规则引擎</span>
            <div class="toolbar-group">
              <el-button v-if="isAdmin" size="small" type="primary" @click="openLlmDialog()">新增/配置模型</el-button>
              <el-button size="small" type="warning" plain @click="testFallback(true, false)">验证主备切换</el-button>
              <el-button size="small" type="danger" plain @click="testFallback(true, true)">验证离线降级</el-button>
            </div>
          </div>
          <el-table :data="llms" size="small">
            <el-table-column prop="provider_name" label="模型服务名称" width="190" />
            <el-table-column prop="model_name" label="模型标识" width="150" />
            <el-table-column prop="api_key_masked" label="API 密钥（掩码）" width="160">
              <template #default="{ row }"><span class="mono-chip">{{ row.api_key_masked || '无需密钥' }}</span></template>
            </el-table-column>
            <el-table-column prop="timeout_ms" label="超时上限(ms)" width="120" align="right" />
            <el-table-column label="路由层级" width="110">
              <template #default="{ row }">
                <el-tag :type="row.is_primary ? 'primary' : 'info'" size="small">{{ row.is_primary ? '主模型' : '备用/降级' }}</el-tag>
              </template>
            </el-table-column>
            <el-table-column v-if="isAdmin" label="操作" width="100" fixed="right">
              <template #default="{ row }">
                <el-button size="small" link type="primary" @click="openLlmDialog(row)">编辑</el-button>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>
      </el-tabs>
    </div>

    <el-dialog v-model="agentDialog" title="注册 AI 智能体" width="480px">
      <el-form label-width="100px">
        <el-form-item label="编码" required><el-input v-model="agentForm.agent_code" placeholder="如 AGT-CUSTOM-01" /></el-form-item>
        <el-form-item label="名称" required><el-input v-model="agentForm.agent_name" /></el-form-item>
        <el-form-item label="业务类型" required>
          <el-select v-model="agentForm.agent_type" style="width: 100%">
            <el-option v-for="(label, key) in AGENT_TYPE_LABELS" :key="key" :label="label" :value="key" />
          </el-select>
        </el-form-item>
        <el-form-item label="绑定模型">
          <el-select v-model="agentForm.llm_id" style="width: 100%">
            <el-option v-for="l in llms" :key="l.llm_id" :label="`${l.provider_name} (${l.model_name})`" :value="l.llm_id" />
          </el-select>
        </el-form-item>
        <el-form-item label="系统提示词"><el-input v-model="agentForm.prompt_tpl" type="textarea" :rows="3" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="agentDialog = false">取消</el-button>
        <el-button type="primary" @click="saveAgent">保存</el-button>
      </template>
    </el-dialog>

    <el-dialog v-model="promptDialog" title="更新提示词模板（留痕前后版本）" width="480px">
      <el-form label-width="95px">
        <el-form-item label="新版本号"><el-input v-model="promptForm.prompt_version" /></el-form-item>
        <el-form-item label="提示词正文"><el-input v-model="promptForm.prompt_tpl" type="textarea" :rows="4" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="promptDialog = false">取消</el-button>
        <el-button type="primary" @click="savePrompt">保存更新</el-button>
      </template>
    </el-dialog>

    <el-dialog v-model="kbDialog" title="新增领域知识文档" width="480px">
      <el-form label-width="95px">
        <el-form-item label="编码" required><el-input v-model="kbForm.kb_code" placeholder="如 KB-TAX-01" /></el-form-item>
        <el-form-item label="知识库名称" required><el-input v-model="kbForm.kb_name" /></el-form-item>
        <el-form-item label="文档标题" required><el-input v-model="kbForm.doc_title" /></el-form-item>
        <el-form-item label="检索 Top-K"><el-input-number v-model="kbForm.top_k" :min="1" :max="20" /></el-form-item>
        <el-form-item label="文档内容" required><el-input v-model="kbForm.doc_content" type="textarea" :rows="4" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="kbDialog = false">取消</el-button>
        <el-button type="primary" @click="saveKb">保存</el-button>
      </template>
    </el-dialog>

    <el-dialog v-model="llmDialog" title="配置大模型与备援路由" width="500px">
      <el-form label-width="110px">
        <el-form-item label="服务商编码" required><el-input v-model="llmForm.provider_code" placeholder="如 openai_backup" /></el-form-item>
        <el-form-item label="服务商名称" required><el-input v-model="llmForm.provider_name" placeholder="如 备用大模型网关" /></el-form-item>
        <el-form-item label="模型标识" required><el-input v-model="llmForm.model_name" placeholder="如 gpt-4o-mini" /></el-form-item>
        <el-form-item label="接口地址"><el-input v-model="llmForm.api_endpoint" placeholder="https://api.openai.com/v1/chat/completions" /></el-form-item>
        <el-form-item label="API 密钥">
          <el-input v-model="llmForm.api_key" type="password" show-password placeholder="留空表示不修改或无需密钥" />
        </el-form-item>
        <el-form-item label="设为主模型"><el-switch v-model="llmPrimary" /></el-form-item>
        <el-form-item label="备援降级模型">
          <el-select v-model="llmForm.fallback_llm_id" clearable placeholder="无" style="width: 100%">
            <el-option v-for="l in llms" :key="l.llm_id" :label="`${l.provider_name} (${l.model_name})`" :value="l.llm_id" />
          </el-select>
        </el-form-item>
        <el-form-item label="超时上限(ms)"><el-input-number v-model="llmForm.timeout_ms" :min="500" :max="60000" :step="500" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="llmDialog = false">取消</el-button>
        <el-button type="primary" @click="saveLlm">保存配置</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue';
import { ElMessage, ElMessageBox } from 'element-plus';
import http, { unwrap } from '@/api/http';
import { useAuthStore } from '@/stores/auth';
import PageHeader from '@/components/PageHeader.vue';
import { AGENT_TYPE_LABELS, formatStepLine } from '@/utils/format';

const auth = useAuthStore();
const isAdmin = computed(() => auth.hasRole('admin'));
const canViewKbAndLlm = computed(() => auth.hasRole('admin', 'analyst'));

const loading = ref(false);
const activeTab = ref('agents');
const agents = ref<Array<Record<string, any>>>([]);
const kbs = ref<Array<Record<string, any>>>([]);
const llms = ref<Array<Record<string, any>>>([]);

const agentDialog = ref(false);
const promptDialog = ref(false);
const kbDialog = ref(false);
const llmDialog = ref(false);
const llmPrimary = ref(false);
const activeAgentId = ref(0);

const agentForm = reactive({
  agent_code: '',
  agent_name: '',
  agent_type: 'calc',
  llm_id: 1,
  tools: ['calc_indicator', 'compare_period'],
  prompt_tpl: '严格依据生效版本报表与指标库公式进行财务分析并附引用。',
});
const promptForm = reactive({ prompt_version: 'V1.1', prompt_tpl: '' });
const kbForm = reactive({ kb_code: '', kb_name: '', doc_title: '', doc_content: '', top_k: 5 });
const llmForm = reactive({
  provider_code: '',
  provider_name: '',
  model_name: '',
  api_endpoint: 'https://api.openai.com/v1/chat/completions',
  api_key: '',
  fallback_llm_id: undefined as number | undefined,
  timeout_ms: 5000,
});

async function loadAll() {
  loading.value = true;
  try {
    agents.value = await unwrap<Array<Record<string, any>>>(http.get('/agents'));
    if (canViewKbAndLlm.value) {
      const [k, l] = await Promise.all([
        unwrap<Array<Record<string, any>>>(http.get('/knowledge-bases')),
        unwrap<Array<Record<string, any>>>(http.get('/llm-configs')),
      ]);
      kbs.value = k;
      llms.value = l;
    }
  } finally {
    loading.value = false;
  }
}

async function saveAgent() {
  await unwrap(http.post('/agents', agentForm));
  ElMessage.success('智能体已注册');
  agentDialog.value = false;
  await loadAll();
}

async function toggleAgent(row: Record<string, any>) {
  await unwrap(http.put(`/agents/${row.agent_id}/status`, { status: row.status === 1 ? 0 : 1 }));
  ElMessage.success('状态已更新');
  await loadAll();
}

function openPromptEdit(row: Record<string, any>) {
  activeAgentId.value = row.agent_id;
  promptForm.prompt_tpl = row.prompt_tpl || '';
  const m = String(row.prompt_version || 'V1.0').match(/^V(\d+)\.(\d+)$/);
  promptForm.prompt_version = m ? `V${m[1]}.${Number(m[2]) + 1}` : 'V1.1';
  promptDialog.value = true;
}

async function savePrompt() {
  await unwrap(http.put(`/agents/${activeAgentId.value}/prompt`, promptForm));
  ElMessage.success('提示词已更新并留痕');
  promptDialog.value = false;
  await loadAll();
}

async function saveKb() {
  await unwrap(http.post('/knowledge-bases', kbForm));
  ElMessage.success('知识文档已保存，请重建索引使其生效');
  kbDialog.value = false;
  await loadAll();
}

async function reindexKb(row: Record<string, any>) {
  await unwrap(http.post(`/knowledge-bases/${row.kb_id}/reindex`));
  ElMessage.success('知识库索引已重建并生效');
  await loadAll();
}

function openLlmDialog(row?: Record<string, any>) {
  if (row) {
    llmForm.provider_code = row.provider_code || '';
    llmForm.provider_name = row.provider_name || '';
    llmForm.model_name = row.model_name || '';
    llmForm.api_endpoint = row.api_endpoint || '';
    llmForm.api_key = '';
    llmForm.fallback_llm_id = row.fallback_llm_id || undefined;
    llmForm.timeout_ms = row.timeout_ms || 5000;
    llmPrimary.value = Boolean(row.is_primary);
  } else {
    llmForm.provider_code = '';
    llmForm.provider_name = '';
    llmForm.model_name = '';
    llmForm.api_endpoint = 'https://api.openai.com/v1/chat/completions';
    llmForm.api_key = '';
    llmForm.fallback_llm_id = undefined;
    llmForm.timeout_ms = 5000;
    llmPrimary.value = false;
  }
  llmDialog.value = true;
}

async function saveLlm() {
  await unwrap(
    http.post('/llm-configs', {
      provider_code: llmForm.provider_code.trim(),
      provider_name: llmForm.provider_name.trim(),
      model_name: llmForm.model_name.trim(),
      api_endpoint: llmForm.api_endpoint.trim() || undefined,
      api_key: llmForm.api_key.trim() || undefined,
      is_primary: llmPrimary.value ? 1 : 0,
      fallback_llm_id: llmForm.fallback_llm_id || undefined,
      timeout_ms: llmForm.timeout_ms,
    })
  );
  ElMessage.success('大模型配置已保存');
  llmDialog.value = false;
  await loadAll();
}

async function testFallback(simPrimary: boolean, simAll: boolean) {
  const res = await unwrap<{ steps: Array<unknown>; final_mode: string; alert_text: string }>(
    http.post('/llm-configs/test-fallback', { simulate_primary_fail: simPrimary, simulate_all_fail: simAll })
  );
  const stepLines = (res.steps || []).map((s, idx) => formatStepLine(s, idx)).join('\n');
  ElMessageBox.alert(`${stepLines}\n\n最终模式：${res.final_mode}\n提示文案：${res.alert_text}`, '主备切换与离线降级演练');
}

onMounted(loadAll);
</script>
