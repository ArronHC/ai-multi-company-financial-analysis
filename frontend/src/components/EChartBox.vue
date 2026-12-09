<template>
  <div ref="chartEl" :style="{ width: '100%', height: height + 'px' }"></div>
</template>

<script setup lang="ts">
import { onMounted, onBeforeUnmount, ref, watch } from 'vue';
import * as echarts from 'echarts';
import type { EChartsOption } from 'echarts';

const props = withDefaults(
  defineProps<{
    option: EChartsOption;
    height?: number;
  }>(),
  { height: 280 }
);

const chartEl = ref<HTMLElement | null>(null);
let instance: echarts.ECharts | null = null;
let ro: ResizeObserver | null = null;

function renderChart() {
  if (!chartEl.value) return;
  if (!instance) {
    instance = echarts.init(chartEl.value);
  }
  instance.setOption(props.option, true);
}

onMounted(() => {
  renderChart();
  if (chartEl.value && typeof ResizeObserver !== 'undefined') {
    ro = new ResizeObserver(() => instance?.resize());
    ro.observe(chartEl.value);
  }
});

watch(
  () => props.option,
  () => renderChart(),
  { deep: true }
);

onBeforeUnmount(() => {
  ro?.disconnect();
  ro = null;
  instance?.dispose();
  instance = null;
});
</script>
