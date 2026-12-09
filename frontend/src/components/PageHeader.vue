<template>
  <div class="ph-wrap">
    <div class="ph-left">
      <div class="ph-title-row">
        <h1>{{ title }}</h1>
        <span v-if="code" class="ph-code">{{ code }}</span>
      </div>
      <p v-if="subtitle" class="ph-sub">{{ subtitle }}</p>
    </div>
    <div v-if="$slots.actions" class="ph-actions">
      <slot name="actions" />
    </div>
  </div>
</template>

<script setup lang="ts">
defineProps<{
  title: string;
  subtitle?: string;
  code?: string;
}>();
</script>

<style scoped>
.ph-wrap {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  justify-content: space-between;
  gap: 14px;
  padding-bottom: 4px;
}
.ph-title-row {
  display: flex;
  align-items: center;
  gap: 10px;
}
.ph-left h1 {
  margin: 0;
  font-size: 21px;
  font-weight: 700;
  color: var(--ink);
  letter-spacing: -0.2px;
}
.ph-code {
  font-family: ui-monospace, Consolas, monospace;
  font-size: 11px;
  color: var(--muted);
  background: #FFFFFF;
  border: 1px solid var(--line);
  border-radius: 999px;
  padding: 2px 8px;
}
.ph-sub {
  margin: 5px 0 0;
  font-size: 13px;
  color: var(--muted);
}
.ph-actions {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
}
</style>
