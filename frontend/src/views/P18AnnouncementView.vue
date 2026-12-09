<template>
  <div class="page-wrap">
    <PageHeader
      title="公告与消息中心"
      subtitle="按当前登录账号独立追踪系统公告、业务通知与风险提醒的阅读状态"
      code="P-18"
    >
      <template #actions>
        <el-button @click="readAll">全部标记为已读</el-button>
        <el-button v-if="canPublish" type="primary" @click="openPublishDialog">发布新公告</el-button>
      </template>
    </PageHeader>

    <div class="surface-card">
      <div class="toolbar-row">
        <el-radio-group v-model="filterMode" size="small">
          <el-radio-button value="all">全部消息 ({{ list.length }})</el-radio-button>
          <el-radio-button value="unread">仅看未读 ({{ list.filter((x) => !x.is_read).length }})</el-radio-button>
        </el-radio-group>
      </div>

      <el-table :data="filteredList">
        <el-table-column label="分类" width="110">
          <template #default="{ row }">
            <el-tag :type="row.notice_type === 'risk' ? 'danger' : 'primary'" size="small" effect="plain">
              {{ NOTICE_TYPE_LABELS[row.notice_type] || row.notice_type }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column label="标题与正文" min-width="340">
          <template #default="{ row }">
            <div style="font-weight: 600">{{ row.title }}</div>
            <div class="section-sub" style="margin-top: 2px">{{ row.content }}</div>
          </template>
        </el-table-column>
        <el-table-column prop="published_at" label="发布时间" width="165" />
        <el-table-column label="阅读状态" width="100" align="center">
          <template #default="{ row }">
            <el-tag :type="row.is_read ? 'success' : 'warning'" size="small" effect="light">
              {{ row.is_read ? '已读' : '未读' }}
            </el-tag>
          </template>
        </el-table-column>
      </el-table>
    </div>

    <el-dialog v-model="pubDialog" title="发布系统 / 业务公告" width="480px">
      <el-form label-width="90px">
        <el-form-item label="分类">
          <el-select v-model="form.notice_type" style="width: 100%">
            <el-option label="业务公告" value="business" />
            <el-option label="系统公告" value="system" />
            <el-option label="风险预警" value="risk" />
          </el-select>
        </el-form-item>
        <el-form-item label="公告标题" required><el-input v-model="form.title" /></el-form-item>
        <el-form-item label="正文内容" required><el-input v-model="form.content" type="textarea" :rows="3" /></el-form-item>
        <el-form-item label="接收范围">
          <el-select v-model="form.target_scope" style="width: 100%">
            <el-option label="全体用户" value="all" />
            <el-option label="指定部门" value="dept" />
          </el-select>
        </el-form-item>
        <el-form-item v-if="form.target_scope === 'dept'" label="目标部门" required>
          <el-select v-model="form.target_dept_id" style="width: 100%" placeholder="请选择接收部门">
            <el-option v-for="d in activeDepartments" :key="d.dept_id" :label="d.dept_name" :value="d.dept_id" />
          </el-select>
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="pubDialog = false">取消</el-button>
        <el-button type="primary" @click="publish">立即发布</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue';
import { ElMessage } from 'element-plus';
import http, { unwrap } from '@/api/http';
import { useAuthStore } from '@/stores/auth';
import PageHeader from '@/components/PageHeader.vue';
import { NOTICE_TYPE_LABELS } from '@/utils/format';

const auth = useAuthStore();
const canPublish = computed(() => auth.hasRole('admin', 'cfo'));

const list = ref<Array<Record<string, any>>>([]);
const departments = ref<Array<Record<string, any>>>([]);
const filterMode = ref<'all' | 'unread'>('all');
const pubDialog = ref(false);
const form = reactive({
  notice_type: 'business',
  title: '',
  content: '',
  target_scope: 'all' as 'all' | 'dept',
  target_dept_id: undefined as number | undefined,
});

const activeDepartments = computed(() => departments.value.filter((d) => d.status === 1));
const filteredList = computed(() => (filterMode.value === 'unread' ? list.value.filter((x) => !x.is_read) : list.value));

async function loadNotices() {
  list.value = await unwrap<Array<Record<string, any>>>(http.get('/announcements'));
}

async function openPublishDialog() {
  if (departments.value.length === 0) {
    departments.value = await unwrap<Array<Record<string, any>>>(http.get('/departments'));
  }
  form.title = '';
  form.content = '';
  form.target_scope = 'all';
  form.target_dept_id = activeDepartments.value[0]?.dept_id;
  pubDialog.value = true;
}

async function readAll() {
  const res = await unwrap<{ marked_count: number }>(http.post('/notifications/read-all'));
  ElMessage.success(`已标记 ${res.marked_count} 条未读消息为已读`);
  await loadNotices();
}

async function publish() {
  if (form.target_scope === 'dept' && !form.target_dept_id) {
    ElMessage.warning('请选择接收公告的目标部门');
    return;
  }
  const payload: Record<string, unknown> = {
    notice_type: form.notice_type,
    title: form.title.trim(),
    content: form.content.trim(),
    target_scope: form.target_scope,
  };
  if (form.target_scope === 'dept') {
    payload.target_dept_id = form.target_dept_id;
  }
  await unwrap(http.post('/announcements', payload));
  ElMessage.success('公告已发布');
  pubDialog.value = false;
  await loadNotices();
}

onMounted(loadNotices);
</script>
