<script setup>
import { onMounted, computed } from 'vue';
import { useStore } from 'dashboard/composables/store';
import { useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ChannelSidebar from './ChannelSidebar.vue';
import ChannelView from './ChannelView.vue';
import VirtualClinicShell from 'dashboard/routes/dashboard/virtualClinic/components/VirtualClinicShell.vue';
import TeamSidebar from 'dashboard/routes/dashboard/virtualClinic/components/team/TeamSidebar.vue';
import TeamHome from 'dashboard/routes/dashboard/virtualClinic/components/team/TeamHome.vue';
import MemoryPanel from 'dashboard/routes/dashboard/virtualClinic/components/team/MemoryPanel.vue';
import { useVirtualClinicConfig } from 'dashboard/routes/dashboard/virtualClinic/composables/useVirtualClinicConfig';
import { useMemoryPanel } from 'dashboard/routes/dashboard/virtualClinic/composables/useMemoryPanel';

const store = useStore();
const route = useRoute();
const { t } = useI18n();

const activeChannelId = computed(() => {
  return Number(route.params.channelId) || null;
});

const activeChannel = computed(() => {
  if (!activeChannelId.value) return null;
  return store.getters['internalChat/getChannelById'](activeChannelId.value);
});

// Accounts with Auris Agents get the "Equipe" screen: the list of people,
// AI teammates and channels, the chat, and what the AI remembers.
const inClinic = computed(
  () =>
    store.getters['accounts/getAccount'](Number(route.params.accountId))
      ?.virtual_clinic_enabled === true
);
const { configs } = useVirtualClinicConfig();
const aiTeam = computed(() => configs.value[route.params.accountId] || null);
const memory = useMemoryPanel();
// The teammate open in the middle, whose memory the right column shows.
const openMember = computed(() =>
  route.name === 'internal_chat_ai'
    ? aiTeam.value?.members.find(m => m.persona === route.params.persona) ||
      null
    : null
);

// Pages of their own in the content area: drafts and an AI teammate.
const isPageRoute = computed(() =>
  ['internal_chat_drafts', 'internal_chat_ai'].includes(route.name)
);

async function fetchChannels() {
  try {
    await store.dispatch('internalChat/get');
  } catch {
    useAlert(t('INTERNAL_CHAT.ERRORS.FETCH_CHANNELS'));
  }
}

onMounted(async () => {
  await fetchChannels();
  // If navigated directly to a channel not in the store (e.g. archived), fetch it
  if (activeChannelId.value && !activeChannel.value) {
    store.dispatch('internalChat/show', activeChannelId.value).catch(() => {});
  }
  store.dispatch('agents/get');
  store.dispatch('teams/get');
});
</script>

<template>
  <VirtualClinicShell :enabled="inClinic" :rail="false">
    <TeamSidebar v-if="inClinic" />
    <ChannelSidebar v-else />
    <div class="flex-1 min-w-0">
      <ChannelView
        v-if="activeChannelId && activeChannel"
        :key="activeChannelId"
        :channel-id="activeChannelId"
      />
      <router-view v-else-if="isPageRoute" />
      <TeamHome v-else-if="inClinic" :members="aiTeam?.members || []" />
      <div
        v-else
        class="flex h-full flex-col items-center justify-center gap-2 bg-n-solid-1"
      >
        <Icon icon="i-lucide-messages-square" class="size-10 text-n-slate-8" />
        <p class="text-sm font-medium text-n-slate-12">
          {{ t('INTERNAL_CHAT.EMPTY_STATE.TITLE') }}
        </p>
        <p class="text-xs text-n-slate-10">
          {{ t('INTERNAL_CHAT.EMPTY_STATE.SUBTITLE') }}
        </p>
      </div>
    </div>
    <MemoryPanel
      v-if="inClinic && memory.open.value"
      :member="openMember"
      :locks="aiTeam?.locks || {}"
      @close="memory.toggle"
    />
  </VirtualClinicShell>
</template>
