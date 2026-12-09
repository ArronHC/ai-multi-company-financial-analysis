<template>
  <div class="page-wrap">
    <PageHeader
      title="系统参数与脱敏策略"
      subtitle="外置维护数据质量阻断阈值、风险权重与角色字段脱敏规则；每次变更均强制留痕审计"
      code="P-15"
    >
      <template #actions>
        <el-button @click="router.push('/p-17')">查看参数变更审计 →</el-button>
      </template>
    </PageHeader>

    <div class="surface-card">
      <el-tabs v-model="activeTab" class="clean-tabs">
        <el-tab-pane :label="`系统运行参数 (${params.length})`" name="params">
          <el-table :data="params">
            <el-table-column label="参数项" min-width="210">
              <template #default="{ row }">
                <div style="font-weight: 600">{{ row.param_name }}</div>
                <div class="section-sub">{{ row.param_code }}</div>
              </template>
            </el-table-column>
            <el-table-column label="当前取值" width="240">
              <template #default="{ row }"><span class="mono-chip">{{ row.param_value }}</span></template>
            </el-table-column>
            <el-table-column prop="value_range" label="合规区间" width="160" />
            <el-table-column prop="description" label="作用说明" min-width="220" />
            <el-table-column v-if="canEditParam" label="操作" width="110" fixed="right">
              <template #default="{ row }">
                <el-button size="small" link type="primary" @click="openEdit(row)">调整参数</el-button>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>

        <el-tab-pane v-if="canViewMask" :label="`字段脱敏策略 (${perms.length})`" name="mask">
          <div class="toolbar-row">
            <span class="section-sub">敏感字段在出库展示、导出与发往大模型前自动按策略脱敏</span>
            <el-button v-if="isAdmin" size="small" type="primary" @click="openPermDialog">新增脱敏策略</el-button>
          </div>
          <el-table :data="perms" size="small">
            <el-table-column label="适用角色" width="145">
              <template #default="{ row }">
                <el-tag size="small" effect="light">{{ ROLE_LABELS[row.role_code] || row.role_code }}</el-tag>
              </template>
            </el-table-column>
            <el-table-column prop="field_name" label="受控字段" width="180">
              <template #default="{ row }"><span class="mono-chip">{{ row.field_name }}</span></template>
            </el-table-column>
            <el-table-column label="脱敏规则" width="130">
              <template #default="{ row }">{{ MASK_RULE_LABELS[row.mask_rule] || row.mask_rule }}</template>
            </el-table-column>
            <el-table-column label="访问范围" width="120">
              <template #default="{ row }">{{ ACCESS_SCOPE_LABELS[row.access_scope] || row.access_scope }}</template>
            </el-table-column>
            <el-table-column label="脱敏效果预览" min-width="210">
              <template #default="{ row }">
                <span class="mono-chip">{{ row.mask_rule === 'full_mask' ? '6222 **** **** ****' : '6222 **** **** 8841' }}</span>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>
      </el-tabs>
    </div>

    <el-dialog v-model="editDialog" :title="`调整参数：${editTarget?.param_name}`" width="460px">
      <el-form label-width="95px">
        <el-form-item label="允许区间">{{ editTarget?.value_range }}</el-form-item>
        <el-form-item label="新参数值" required><el-input v-model="editForm.param_value" /></el-form-item>
        <el-form-item label="变更原因" required><el-input v-model="editForm.change_reason" type="textarea" :rows="2" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="editDialog = false">取消</el-button>
        <el-button type="primary" @click="saveParam">确认保存</el-button>
      </template>
    </el-dialog>

    <el-dialog v-model="permDialog" title="新增字段脱敏策略" width="460px">
      <el-form label-width="95px">
        <el-form-item label="适用角色">
          <el-select v-model="permForm.role_code" style="width: 100%">
            <el-option v-for="r in ['analyst', 'cfo', 'ir', 'auditor']" :key="r" :label="ROLE_LABELS[r]" :value="r" />
          </el-select>
        </el-form-item>
        <el-form-item label="适用公司">
          <el-select v-model="permForm.company_id" style="width: 100%">
            <el-option
              v-for="c in companyStore.companies"
              :key="c.company_id"
              :label="`${c.short_name || c.company_name} (${c.stock_code})`"
              :value="c.company_id"
            />
          </el-select>
        </el-form-item>
        <el-form-item label="受控字段"><el-input v-model="permForm.field_name" /></el-form-item>
        <el-form-item label="脱敏规则">
          <el-select v-model="permForm.mask_rule" style="width: 100%">
            <el-option label="保留末4位 (keep_last4)" value="keep_last4" />
            <el-option label="完全掩码 (full_mask)" value="full_mask" />
          </el-select>
        </el-form-item>
        <el-form-item label="访问范围">
          <el-select v-model="permForm.access_scope" style="width: 100%">
            <el-option label="仅查看 (read)" value="read" />
            <el-option label="仅导出 (export)" value="export" />
            <el-option label="查看并导出 (all)" value="all" />
            <el-option label="全部范围 (*)" value="*" />
          </el-select>
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="permDialog = false">取消</el-button>
        <el-button type="primary" @click="savePerm">保存策略</el-button>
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
import { ACCESS_SCOPE_LABELS, MASK_RULE_LABELS, ROLE_LABELS } from '@/utils/format';

const router = useRouter();
const auth = useAuthStore();
const companyStore = useCompanyStore();
const isAdmin = computed(() => auth.hasRole('admin'));
const canEditParam = computed(() => auth.hasRole('admin', 'cfo'));
const canViewMask = computed(() => auth.hasRole('admin', 'auditor'));

const activeTab = ref('params');
const params = ref<Array<Record<string, any>>>([]);
const perms = ref<Array<Record<string, any>>>([]);
const editDialog = ref(false);
const permDialog = ref(false);
const editTarget = ref<Record<string, any> | null>(null);
const editForm = reactive({ param_value: '', change_reason: '' });
const permForm = reactive({ role_code: 'ir', company_id: 1, field_name: 'bank_account', mask_rule: 'keep_last4', access_scope: 'read' });

function openPermDialog() {
  permForm.company_id = companyStore.effectiveCompanyId;
  permDialog.value = true;
}

async function loadAll() {
  await companyStore.ensureLoaded();
  permForm.company_id = companyStore.effectiveCompanyId;
  const tasks: Array<Promise<unknown>> = [
    unwrap<Array<Record<string, any>>>(http.get('/parameters')).then((p) => {
      params.value = p;
    }),
  ];
  if (canViewMask.value) {
    tasks.push(
      unwrap<Array<Record<string, any>>>(http.get('/data-permissions')).then((dp) => {
        perms.value = dp;
      })
    );
  }
  await Promise.all(tasks);
}

function openEdit(row: Record<string, any>) {
  editTarget.value = row;
  editForm.param_value = row.param_value;
  editForm.change_reason = '';
  editDialog.value = true;
}

async function saveParam() {
  if (!editTarget.value || !editForm.change_reason.trim()) return ElMessage.warning('请填写变更原因');
  await unwrap(http.put(`/parameters/${editTarget.value.param_code}`, editForm));
  ElMessage.success('参数已更新并写入审计日志');
  editDialog.value = false;
  await loadAll();
}

async function savePerm() {
  await unwrap(http.post('/data-permissions', permForm));
  ElMessage.success('脱敏策略已保存');
  permDialog.value = false;
  await loadAll();
}

onMounted(loadAll);
</script>
