<template>
  <div class="page-wrap">
    <PageHeader
      title="统一数据字典"
      subtitle="集中维护行业分类、会计科目大类与指标能力维度枚举；支持同类型编码防重与被引用保护"
      code="P-16"
    >
      <template #actions>
        <el-button v-if="isAdmin" type="primary" @click="openDialog()">新增字典项</el-button>
      </template>
    </PageHeader>

    <div class="surface-card">
      <div class="toolbar-row">
        <el-radio-group v-model="dictType" @change="loadDict">
          <el-radio-button value="">全部类型</el-radio-button>
          <el-radio-button v-for="(label, key) in DICT_TYPE_LABELS" :key="key" :value="key">{{ label }}</el-radio-button>
        </el-radio-group>
      </div>

      <el-table :data="items">
        <el-table-column label="字典分类" width="130">
          <template #default="{ row }">
            <el-tag size="small" effect="plain">{{ DICT_TYPE_LABELS[row.dict_type] || row.dict_type }}</el-tag>
          </template>
        </el-table-column>
        <el-table-column prop="item_code" label="字典编码" width="160">
          <template #default="{ row }"><span class="mono-chip">{{ row.item_code }}</span></template>
        </el-table-column>
        <el-table-column prop="item_name" label="中文名称" width="160" />
        <el-table-column prop="sort_order" label="排序" width="85" align="center" />
        <el-table-column label="状态" width="95">
          <template #default="{ row }">
            <el-tag :type="row.status === 1 ? 'success' : 'info'" size="small">{{ row.status === 1 ? '启用' : '停用' }}</el-tag>
          </template>
        </el-table-column>
        <el-table-column prop="remark" label="备注说明" min-width="200" />
        <el-table-column v-if="isAdmin" label="操作" width="140" fixed="right">
          <template #default="{ row }">
            <el-button size="small" link type="primary" @click="openDialog(row)">编辑</el-button>
            <el-button size="small" link :type="row.status === 1 ? 'danger' : 'success'" @click="toggleStatus(row)">
              {{ row.status === 1 ? '停用' : '启用' }}
            </el-button>
          </template>
        </el-table-column>
      </el-table>
    </div>

    <el-dialog v-model="addDialog" :title="form.dict_id ? '编辑数据字典项' : '新增数据字典项'" width="440px">
      <el-form label-width="95px">
        <el-form-item label="字典分类" required>
          <el-select v-model="form.dict_type" style="width: 100%">
            <el-option v-for="(label, key) in DICT_TYPE_LABELS" :key="key" :label="label" :value="key" />
          </el-select>
        </el-form-item>
        <el-form-item label="编码" required><el-input v-model="form.item_code" placeholder="如 ENERGY" /></el-form-item>
        <el-form-item label="中文名称" required><el-input v-model="form.item_name" placeholder="如 新能源" /></el-form-item>
        <el-form-item label="排序权重"><el-input-number v-model="form.sort_order" :min="0" :max="999" /></el-form-item>
        <el-form-item label="备注"><el-input v-model="form.remark" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="addDialog = false">取消</el-button>
        <el-button type="primary" @click="saveDict">保存</el-button>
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
import { DICT_TYPE_LABELS } from '@/utils/format';

const auth = useAuthStore();
const isAdmin = computed(() => auth.hasRole('admin'));

const dictType = ref('');
const items = ref<Array<Record<string, any>>>([]);
const addDialog = ref(false);
const form = reactive({
  dict_id: undefined as number | undefined,
  dict_type: 'industry',
  item_code: '',
  item_name: '',
  sort_order: 40,
  status: 1,
  remark: '',
});

function openDialog(row?: Record<string, any>) {
  if (row) {
    form.dict_id = row.dict_id;
    form.dict_type = row.dict_type;
    form.item_code = row.item_code;
    form.item_name = row.item_name;
    form.sort_order = row.sort_order ?? 0;
    form.status = row.status ?? 1;
    form.remark = row.remark || '';
  } else {
    form.dict_id = undefined;
    form.dict_type = dictType.value || 'industry';
    form.item_code = '';
    form.item_name = '';
    form.sort_order = 40;
    form.status = 1;
    form.remark = '';
  }
  addDialog.value = true;
}

async function loadDict() {
  items.value = await unwrap<Array<Record<string, any>>>(
    http.get('/dictionaries', { params: { dict_type: dictType.value || undefined } })
  );
}

async function saveDict() {
  await unwrap(
    http.post('/dictionaries', {
      dict_id: form.dict_id,
      dict_type: form.dict_type,
      item_code: form.item_code.trim(),
      item_name: form.item_name.trim(),
      sort_order: form.sort_order,
      status: form.status,
      remark: form.remark.trim() || undefined,
    })
  );
  ElMessage.success(form.dict_id ? '字典项已更新' : '字典项已保存');
  addDialog.value = false;
  await loadDict();
}

async function toggleStatus(row: Record<string, any>) {
  await unwrap(http.put(`/dictionaries/${row.dict_id}/status`, { status: row.status === 1 ? 0 : 1 }));
  ElMessage.success('状态已更新');
  await loadDict();
}

onMounted(loadDict);
</script>
