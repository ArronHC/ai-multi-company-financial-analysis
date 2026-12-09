<template>
  <div class="kpi-card" :class="[`tone-${tone}`, { clickable }]" @click="clickable && $emit('click')">
    <div class="kpi-top">
      <span class="kpi-label">{{ label }}</span>
      <el-tag v-if="badge" :type="badgeType" size="small" effect="light" round>{{ badge }}</el-tag>
    </div>
    <div class="kpi-body tabular">
      <span class="kpi-value">{{ value }}</span>
      <span v-if="unit" class="kpi-unit">{{ unit }}</span>
    </div>
    <div v-if="hint" class="kpi-hint">{{ hint }}</div>
  </div>
</template>

<script setup lang="ts">
withDefaults(
  defineProps<{
    label: string;
    value: string | number;
    unit?: string;
    hint?: string;
    badge?: string;
    badgeType?: 'primary' | 'success' | 'warning' | 'danger' | 'info';
    tone?: 'default' | 'primary' | 'success' | 'warning' | 'danger';
    clickable?: boolean;
  }>(),
  {
    tone: 'default',
    badgeType: 'info',
    clickable: false,
  }
);
defineEmits<{ (e: 'click'): void }>();
</script>

<style scoped>
.kpi-card {
  background: var(--card);
  border: 1px solid var(--line);
  border-radius: var(--radius);
  padding: 16px 18px;
  box-shadow: var(--shadow-card);
  display: flex;
  flex-direction: column;
  gap: 8px;
  border-top: 3px solid var(--line);
  transition: transform 0.15s ease, box-shadow 0.15s ease;
}
.kpi-card.clickable {
  cursor: pointer;
}
.kpi-card.clickable:hover {
  transform: translateY(-2px);
  box-shadow: 0 6px 18px rgba(15, 23, 42, 0.07);
}
.kpi-card.tone-primary {
  border-top-color: var(--navy);
}
.kpi-card.tone-success {
  border-top-color: var(--emerald);
}
.kpi-card.tone-warning {
  border-top-color: var(--amber);
}
.kpi-card.tone-danger {
  border-top-color: var(--danger);
  background: linear-gradient(180deg, #FFFFFF 0%, #FFF8F8 100%);
}
.kpi-top {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
}
.kpi-label {
  font-size: 13px;
  font-weight: 500;
  color: var(--muted);
}
.kpi-body {
  display: flex;
  align-items: baseline;
  gap: 5px;
}
.kpi-value {
  font-size: 27px;
  font-weight: 700;
  color: var(--ink);
  line-height: 1.15;
}
.kpi-card.tone-danger .kpi-value {
  color: var(--danger);
}
.kpi-unit {
  font-size: 13px;
  font-weight: 500;
  color: var(--muted);
}
.kpi-hint {
  font-size: 12px;
  color: var(--muted);
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
</style>
