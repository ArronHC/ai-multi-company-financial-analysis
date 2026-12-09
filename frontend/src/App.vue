<template>
  <router-view v-if="isStandalone" />
  <AppShell v-else>
    <router-view />
  </AppShell>
</template>

<script setup lang="ts">
import { computed } from 'vue';
import { useRoute } from 'vue-router';
import AppShell from '@/layouts/AppShell.vue';
import type { PageMeta } from '@/router';

const route = useRoute();
const isStandalone = computed(() => Boolean((route.meta as unknown as Partial<PageMeta>).standalone));
</script>
