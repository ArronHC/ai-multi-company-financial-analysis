<template>
  <div class="page-wrap">
    <PageHeader
      title="操作审计日志"
      subtitle="日志只增不改不删：全量记录登录、参数变更、智能体提示词与输出、报告发布及越权拒绝证据"
      code="P-17"
    >
      <template #actions>
        <el-button v-if="canExport" type="success" plain @click="exportLogs">导出审计证据 (CSV)</el-button>
      </template>
    </PageHeader>

    <div class="surface-card">
      <div class="toolbar-row">
        <div class="toolbar-group">
          <el-input v-model="operator" placeholder="按操作人检索" clearable style="width: 150px" @keyup.enter="onSearch" />
          <el-select v-model="moduleCode" clearable placeholder="全部业务模块" style="width: 145px" @change="onSearch">
            <el-option v-for="(label, key) in MODULE_LABELS" :key="key" :label="label" :value="key" />
          </el-select>
          <el-date-picker
            v-model="dateRange"
            type="daterange"
            value-format="YYYY-MM-DD"
            start-placeholder="开始日期"
            end-placeholder="结束日期"
            style="width: 240px"
            @change="onSearch"
          />
          <el-button type="primary" plain @click="onSearch">查询</el-button>
        </div>
      </div>

      <el-table :data="logs" v-loading="loading">
        <el-table-column prop="log_id" label="编号" width="70" align="center" />
        <el-table-column prop="operator_name" label="操作人" width="115" />
        <el-table-column label="业务模块" width="115">
          <template #default="{ row }">
            <el-tag size="small" effect="plain">{{ MODULE_LABELS[row.module_code] || row.module_code }}</el-tag>
          </template>
        </el-table-column>
        <el-table-column prop="action_type" label="动作" width="100" />
        <el-table-column prop="target_name" label="目标对象" width="170" show-overflow-tooltip />
        <el-table-column prop="change_reason" label="原因 / 摘要" min-width="200" show-overflow-tooltip />
        <el-table-column prop="source_ip" label="来源 IP" width="120" />
        <el-table-column label="结果" width="95">
          <template #default="{ row }">
            <el-tag :type="row.result_status === 1 ? 'success' : 'danger'" size="small" effect="light">
              {{ row.result_status === 1 ? '成功' : '拦截/失败' }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column prop="created_at" label="时间" width="165" />
        <el-table-column label="证据" width="75" fixed="right">
          <template #default="{ row }">
            <el-button size="small" link type="primary" @click="openDetail(row)">详情</el-button>
          </template>
        </el-table-column>
      </el-table>

      <div style="display: flex; justify-content: flex-end; margin-top: 14px">
        <el-pagination
          v-model:current-page="page"
          v-model:page-size="pageSize"
          :total="total"
          :page-sizes="[20, 50, 100]"
          layout="total, sizes, prev, pager, next"
          size="small"
          @current-change="loadLogs"
          @size-change="onSearch"
        />
      </div>
    </div>

    <el-drawer v-model="detailDrawer" :title="`审计证据详情 #${detailRow?.log_id || ''}`" size="480px">
      <el-descriptions v-if="detailRow" :column="1" border>
        <el-descriptions-item label="操作人 / IP">{{ detailRow.operator_name }}（{{ detailRow.source_ip || '—' }}）</el-descriptions-item>
        <el-descriptions-item label="模块 / 动作">{{ MODULE_LABELS[detailRow.module_code] || detailRow.module_code }} / {{ detailRow.action_type }}</el-descriptions-item>
        <el-descriptions-item label="目标对象">{{ detailRow.target_type }} #{{ detailRow.target_id }}（{{ detailRow.target_name }}）</el-descriptions-item>
        <el-descriptions-item label="变更前值">{{ detailRow.before_val ?? '—' }}</el-descriptions-item>
        <el-descriptions-item label="变更后值">{{ detailRow.after_val ?? '—' }}</el-descriptions-item>
        <el-descriptions-item label="提示词摘要">{{ detailRow.prompt_summary ?? '—' }}</el-descriptions-item>
        <el-descriptions-item label="输出摘要">{{ detailRow.output_summary ?? '—' }}</el-descriptions-item>
        <el-descriptions-item label="变更原因">{{ detailRow.change_reason ?? '—' }}</el-descriptions-item>
        <el-descriptions-item label="错误信息">{{ detailRow.error_msg || '无' }}</el-descriptions-item>
      </el-descriptions>
    </el-drawer>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue';
import { ElMessage } from 'element-plus';
import http, { unwrap, type PageResult } from '@/api/http';
import { useAuthStore } from '@/stores/auth';
import PageHeader from '@/components/PageHeader.vue';
import { MODULE_LABELS } from '@/utils/format';

const auth = useAuthStore();
const canExport = computed(() => auth.hasRole('auditor', 'admin'));

const loading = ref(false);
const operator = ref('');
const moduleCode = ref<string | undefined>(undefined);
const dateRange = ref<[string, string] | null>(null);
const page = ref(1);
const pageSize = ref(20);
const total = ref(0);
const logs = ref<Array<Record<string, any>>>([]);
const detailDrawer = ref(false);
const detailRow = ref<Record<string, any> | null>(null);

function filterParams() {
  return {
    operator: operator.value || undefined,
    module_code: moduleCode.value || undefined,
    start_at: dateRange.value?.[0] || undefined,
    end_at: dateRange.value?.[1] || undefined,
  };
}

function onSearch() {
  page.value = 1;
  loadLogs();
}

async function loadLogs() {
  loading.value = true;
  try {
    const res = await unwrap<PageResult<Record<string, any>>>(
      http.get('/audit-logs', { params: { ...filterParams(), page: page.value, page_size: pageSize.value } })
    );
    logs.value = res.items;
    total.value = res.total;
  } finally {
    loading.value = false;
  }
}

function openDetail(row: Record<string, any>) {
  detailRow.value = row;
  detailDrawer.value = true;
}

async function exportLogs() {
  const res = await unwrap<{ filename: string; content: string }>(
    http.get('/audit-logs/export', { params: filterParams() })
  );
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([res.content], { type: 'text/csv;charset=utf-8' }));
  a.download = res.filename;
  a.click();
  ElMessage.success('审计证据已导出');
}

onMounted(loadLogs);
</script>
