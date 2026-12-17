<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';

const { t } = useI18n();
const notificationMetadata = useMapGetter('notifications/getMeta');

const unreadCount = computed(() => {
  const count = notificationMetadata.value?.unreadCount;
  if (!count) return '';
  return count < 100 ? `${count}` : '99+';
});
</script>

<template>
  <router-link
    :to="{ name: 'notifications_index' }"
    class="relative grid size-9 flex-shrink-0 place-content-center rounded-full text-n-slate-11 transition-colors hover:bg-n-alpha-2 hover:text-n-slate-12 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-n-ring"
    :title="t('SIDEBAR.NOTIFICATIONS')"
    :aria-label="t('SIDEBAR.NOTIFICATIONS')"
  >
    <span class="i-lucide-bell size-5" />
    <span
      v-if="unreadCount"
      class="absolute -top-0.5 ltr:-right-0.5 rtl:-left-0.5 grid min-w-4 place-items-center rounded-full bg-n-ruby-9 px-1 py-0.5 text-xxs leading-none text-white"
    >
      {{ unreadCount }}
    </span>
  </router-link>
</template>
