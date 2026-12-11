<template>
  <div class="page-wrap">
    <PageHeader
      title="组织与权限管理"
      subtitle="维护公司部门树、用户启停生命周期及 RBAC 五类角色权限矩阵（服务端强制鉴权）"
      code="P-03"
    >
      <template #actions>
        <template v-if="isAdmin">
          <el-button @click="importDialog = true">批量导入</el-button>
          <el-button @click="deptDialog = true">新增部门</el-button>
          <el-button type="primary" @click="openUserModal">新增用户</el-button>
        </template>
      </template>
    </PageHeader>

    <div class="surface-card">
      <el-tabs v-model="activeTab" class="clean-tabs">
        <el-tab-pane :label="`用户管理 (${userTotal})`" name="users">
          <div class="toolbar-row">
            <div class="toolbar-group">
              <el-select v-model="filterDept" placeholder="按部门筛选" clearable style="width: 165px" @change="onSearchUsers">
                <el-option v-for="d in departments" :key="d.dept_id" :label="d.dept_name" :value="d.dept_id" />
              </el-select>
              <el-input v-model="keyword" placeholder="搜索工号或姓名" clearable style="width: 200px" @keyup.enter="onSearchUsers" />
              <el-button type="primary" plain @click="onSearchUsers">查询</el-button>
            </div>
          </div>

          <el-table :data="users" v-loading="loading">
            <el-table-column label="用户" min-width="160">
              <template #default="{ row }">
                <div style="font-weight: 600">{{ row.real_name }}</div>
                <div class="section-sub">{{ row.username }}</div>
              </template>
            </el-table-column>
            <el-table-column prop="dept_name" label="归属部门" width="140" />
            <el-table-column prop="job_title" label="岗位" width="140" />
            <el-table-column label="角色" width="145">
              <template #default="{ row }">
                <el-tag size="small" effect="light">{{ ROLE_LABELS[row.role_code] || row.role_code }}</el-tag>
              </template>
            </el-table-column>
            <el-table-column label="状态" width="90">
              <template #default="{ row }">
                <el-tag :type="row.status === 1 ? 'success' : 'danger'" size="small">{{ row.status === 1 ? '启用' : '停用' }}</el-tag>
              </template>
            </el-table-column>
            <el-table-column prop="last_login_at" label="最近登录" width="165" />
            <el-table-column v-if="isAdmin" label="操作" width="180" fixed="right">
              <template #default="{ row }">
                <el-button size="small" link type="primary" @click="openRoleEdit(row)">调整角色</el-button>
                <el-popconfirm :title="`确定${row.status === 1 ? '停用' : '启用'}用户 ${row.username} 吗？`" @confirm="toggleUserStatus(row)">
                  <template #reference>
                    <el-button size="small" link :type="row.status === 1 ? 'danger' : 'success'">
                      {{ row.status === 1 ? '停用' : '启用' }}
                    </el-button>
                  </template>
                </el-popconfirm>
              </template>
            </el-table-column>
          </el-table>

          <div style="display: flex; justify-content: flex-end; margin-top: 14px">
            <el-pagination
              v-model:current-page="userPage"
              v-model:page-size="userPageSize"
              :total="userTotal"
              :page-sizes="[10, 20, 50]"
              layout="total, sizes, prev, pager, next"
              size="small"
              @current-change="loadUsers"
              @size-change="onSearchUsers"
            />
          </div>
        </el-tab-pane>

        <el-tab-pane :label="`部门架构 (${departments.length})`" name="depts">
          <div class="notice-bar" style="margin-bottom: 14px">
            <span>组织约束：停用部门前必须先迁移其下属活跃用户，存在未迁移用户时服务端将自动拦截。</span>
          </div>
          <el-table :data="departments" size="small">
            <el-table-column prop="dept_code" label="部门编码" width="140">
              <template #default="{ row }"><span class="mono-chip">{{ row.dept_code }}</span></template>
            </el-table-column>
            <el-table-column prop="dept_name" label="部门名称" min-width="180" />
            <el-table-column prop="level" label="层级" width="90" align="center" />
            <el-table-column label="状态" width="100">
              <template #default="{ row }">
                <el-tag :type="row.status === 1 ? 'success' : 'info'" size="small">{{ row.status === 1 ? '启用' : '停用' }}</el-tag>
              </template>
            </el-table-column>
            <el-table-column v-if="isAdmin" label="操作" width="120">
              <template #default="{ row }">
                <el-button size="small" link :type="row.status === 1 ? 'danger' : 'success'" @click="toggleDeptStatus(row)">
                  {{ row.status === 1 ? '停用' : '启用' }}
                </el-button>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>

        <el-tab-pane :label="`RBAC 角色矩阵 (${roles.length})`" name="roles">
          <el-table :data="roles">
            <el-table-column label="角色" width="160">
              <template #default="{ row }">
                <div style="font-weight: 600">{{ row.role_name }}</div>
                <div class="section-sub">{{ row.role_code }}</div>
              </template>
            </el-table-column>
            <el-table-column prop="description" label="职责边界" min-width="240" />
            <el-table-column label="已授权能力" min-width="280">
              <template #default="{ row }">
                <el-space wrap :size="6">
                  <el-tag v-for="t in formatPermissionTags(row.permissions)" :key="t" size="small" effect="plain">{{ t }}</el-tag>
                </el-space>
              </template>
            </el-table-column>
            <el-table-column v-if="isAdmin" label="操作" width="120" fixed="right">
              <template #default="{ row }">
                <el-button size="small" link type="primary" @click="openPermMatrix(row)">配置权限</el-button>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>
      </el-tabs>
    </div>

    <el-dialog v-model="userDialog" title="新增用户" width="460px">
      <el-form label-width="90px">
        <el-form-item label="工号" required><el-input v-model="userForm.username" /></el-form-item>
        <el-form-item label="姓名" required><el-input v-model="userForm.real_name" /></el-form-item>
        <el-form-item label="邮箱"><el-input v-model="userForm.email" /></el-form-item>
        <el-form-item label="归属部门" required>
          <el-select v-model="userForm.dept_id" style="width: 100%">
            <el-option v-for="d in departments" :key="d.dept_id" :label="d.dept_name" :value="d.dept_id" />
          </el-select>
        </el-form-item>
        <el-form-item label="分配角色" required>
          <el-select v-model="userForm.role_code" style="width: 100%">
            <el-option v-for="r in roles" :key="r.role_code" :label="r.role_name" :value="r.role_code" />
          </el-select>
        </el-form-item>
        <el-form-item label="岗位"><el-input v-model="userForm.job_title" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="userDialog = false">取消</el-button>
        <el-button type="primary" @click="createUser">保存</el-button>
      </template>
    </el-dialog>

    <el-dialog v-model="deptDialog" title="新增部门" width="420px">
      <el-form label-width="90px">
        <el-form-item label="部门编码" required><el-input v-model="deptForm.dept_code" placeholder="如 DEPT-RISK" /></el-form-item>
        <el-form-item label="部门名称" required><el-input v-model="deptForm.dept_name" placeholder="如 风险合规部" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="deptDialog = false">取消</el-button>
        <el-button type="primary" @click="createDept">保存</el-button>
      </template>
    </el-dialog>

    <el-dialog v-model="roleDialog" title="调整用户角色" width="420px">
      <el-form label-width="90px">
        <el-form-item label="目标用户">{{ editTarget?.real_name }} ({{ editTarget?.username }})</el-form-item>
        <el-form-item label="新角色">
          <el-select v-model="editRoleCode" style="width: 100%">
            <el-option v-for="r in roles" :key="r.role_code" :label="r.role_name" :value="r.role_code" />
          </el-select>
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="roleDialog = false">取消</el-button>
        <el-button type="primary" @click="saveUserRole">确认保存</el-button>
      </template>
    </el-dialog>

    <el-dialog v-model="permMatrixDialog" :title="`配置角色权限矩阵：${permTarget?.role_name || ''}`" width="520px">
      <div class="notice-bar" style="margin-bottom: 12px">
        <span>修改权限矩阵后将记录前后值审计日志，并使该角色在线用户的旧令牌失效。</span>
      </div>
      <el-input v-model="permMatrixJson" type="textarea" :rows="8" />
      <template #footer>
        <el-button @click="permMatrixDialog = false">取消</el-button>
        <el-button type="primary" @click="saveRolePermissions">保存权限矩阵</el-button>
      </template>
    </el-dialog>

    <el-dialog v-model="importDialog" title="批量导入用户" width="500px">
      <el-input v-model="importJson" type="textarea" :rows="6" />
      <template #footer>
        <el-button @click="importDialog = false">取消</el-button>
        <el-button type="primary" @click="runImport">执行导入</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue';
import { ElMessage } from 'element-plus';
import http, { unwrap, type PageResult } from '@/api/http';
import { useAuthStore } from '@/stores/auth';
import { useCompanyStore } from '@/stores/company';
import PageHeader from '@/components/PageHeader.vue';
import { ROLE_LABELS, formatPermissionTags } from '@/utils/format';

const auth = useAuthStore();
const companyStore = useCompanyStore();
const isAdmin = computed(() => auth.hasRole('admin'));

const loading = ref(false);
const activeTab = ref('users');
const users = ref<Array<Record<string, any>>>([]);
const userTotal = ref(0);
const userPage = ref(1);
const userPageSize = ref(20);
const departments = ref<Array<Record<string, any>>>([]);
const roles = ref<Array<Record<string, any>>>([]);
const filterDept = ref<number | undefined>(undefined);
const keyword = ref('');

const userDialog = ref(false);
const deptDialog = ref(false);
const roleDialog = ref(false);
const importDialog = ref(false);
const permMatrixDialog = ref(false);
const editTarget = ref<Record<string, any> | null>(null);
const permTarget = ref<Record<string, any> | null>(null);
const permMatrixJson = ref('{}');
const editRoleCode = ref('analyst');
const importJson = ref(JSON.stringify([{ username: 'analyst02', real_name: '测试分析师2', dept_code: 'DEPT-FIN', role_code: 'analyst', job_title: '财务分析师' }], null, 2));

const userForm = reactive({ username: '', real_name: '', email: '', dept_id: 2, role_code: 'analyst', job_title: '财务分析师' });
const deptForm = reactive({ dept_code: '', dept_name: '', parent_id: 1, level: 2 });

async function loadAll() {
  loading.value = true;
  try {
    const [d, r] = await Promise.all([
      unwrap<Array<Record<string, any>>>(http.get('/departments')),
      unwrap<Array<Record<string, any>>>(http.get('/roles')),
    ]);
    departments.value = d;
    roles.value = r;
    await loadUsers();
  } finally {
    loading.value = false;
  }
}

function onSearchUsers() {
  userPage.value = 1;
  loadUsers();
}

async function loadUsers() {
  const res = await unwrap<PageResult<Record<string, any>>>(
    http.get('/users', {
      params: {
        dept_id: filterDept.value,
        keyword: keyword.value || undefined,
        page: userPage.value,
        page_size: userPageSize.value,
      },
    })
  );
  users.value = res.items;
  userTotal.value = res.total;
}

function openUserModal() {
  userForm.username = '';
  userForm.real_name = '';
  userForm.email = '';
  userDialog.value = true;
}

async function createUser() {
  await unwrap(http.post('/users', { ...userForm, email: userForm.email.trim() || undefined }));
  ElMessage.success('用户已创建');
  userDialog.value = false;
  await loadUsers();
}

async function toggleUserStatus(row: Record<string, any>) {
  const next = row.status === 1 ? 0 : 1;
  await unwrap(http.put(`/users/${row.user_id}/status`, { status: next }));
  ElMessage.success(next === 1 ? '已启用用户' : '已停用用户');
  await loadUsers();
}

function openRoleEdit(row: Record<string, any>) {
  editTarget.value = row;
  editRoleCode.value = row.role_code;
  roleDialog.value = true;
}

async function saveUserRole() {
  if (!editTarget.value) return;
  await companyStore.ensureLoaded();
  const ids = companyStore.allCompanyIds.length ? companyStore.allCompanyIds : [companyStore.effectiveCompanyId];
  await unwrap(http.put(`/users/${editTarget.value.user_id}/role`, { role_code: editRoleCode.value, company_ids: ids }));
  ElMessage.success('角色已更新');
  roleDialog.value = false;
  await loadUsers();
}

function openPermMatrix(row: Record<string, any>) {
  permTarget.value = row;
  permMatrixJson.value = JSON.stringify(row.permissions || {}, null, 2);
  permMatrixDialog.value = true;
}

async function saveRolePermissions() {
  if (!permTarget.value) return;
  let parsed: Record<string, unknown>;
  try {
    parsed = JSON.parse(permMatrixJson.value);
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
      throw new Error('invalid');
    }
  } catch {
    ElMessage.warning('权限矩阵必须是合法 JSON 对象');
    return;
  }
  await unwrap(http.put(`/roles/${permTarget.value.role_code}`, { permissions: parsed }));
  ElMessage.success('角色权限矩阵已更新并写入审计日志');
  permMatrixDialog.value = false;
  await loadAll();
}

async function createDept() {
  await unwrap(http.post('/departments', deptForm));
  ElMessage.success('部门已新增');
  deptDialog.value = false;
  await loadAll();
}

async function toggleDeptStatus(row: Record<string, any>) {
  await unwrap(http.put(`/departments/${row.dept_id}/status`, { status: row.status === 1 ? 0 : 1 }));
  ElMessage.success('部门状态已更新');
  await loadAll();
}

async function runImport() {
  let rows: unknown;
  try {
    rows = JSON.parse(importJson.value);
  } catch {
    ElMessage.warning('导入内容必须是合法 JSON 数组');
    return;
  }
  const res = await unwrap<{ created_count: number; skipped: Array<unknown> }>(http.post('/users/import', { rows }));
  ElMessage.success(`导入 ${res.created_count} 条，跳过 ${res.skipped.length} 条`);
  importDialog.value = false;
  await loadUsers();
}

onMounted(loadAll);
</script>
