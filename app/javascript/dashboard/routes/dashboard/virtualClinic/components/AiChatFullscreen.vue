<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import AiChatPanel from './AiChatPanel.vue';
import AgentAvatar from './team/AgentAvatar.vue';
import { missingActionFor } from '../teamStatus';
import { useVirtualClinicConfig } from '../composables/useVirtualClinicConfig';
import { useHelenaNews } from '../composables/useHelenaNews';

// The chat with an AI teammate, in the middle of the Equipe screen like a chat
// with a person. When the chat is off (no MCP or no OpenAI key) it says why
// in the same place, with the way to turn it on for whoever can.
const NEWS_PERSONA = 'manager';

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const { configs, load } = useVirtualClinicConfig();
const alertCounts = useMapGetter('virtualClinic/getAlertCounts');
const currentUser = useMapGetter('getCurrentUser');
const news = useHelenaNews(computed(() => currentUser.value?.id));

const accountId = computed(() => route.params.accountId);
const aiTeam = computed(() => configs.value[accountId.value] || null);
const member = computed(
  () =>
    aiTeam.value?.members.find(
      m => m.persona === route.params.persona && m.chat_access
    ) || null
);
const chatOn = computed(() => member.value?.chat_enabled === true);
const offReason = computed(() =>
  t(
    `VIRTUAL_CLINIC.ABOUT.FOOTER_OFF.${(aiTeam.value?.chat_missing || 'role').toUpperCase()}`
  )
);
const action = computed(() =>
  aiTeam.value?.can_manage_settings
    ? missingActionFor(aiTeam.value?.chat_missing, t)
    : null
);
// The manager's news for this person, shown once when her chat opens.
const shownNews = ref(null);

// A question picked in the teammate's ⓘ on the map, left in the field once.
const question = computed(() => route.query.question || '');
const clearQuestion = () => router.replace({ query: {} });

// The list in the chat keeps this page and changes the persona.
const open = async () => {
  if (route.name !== 'internal_chat_ai') return;
  shownNews.value = null;
  await load(accountId.value);
  if (!member.value) {
    router.replace({
      name: 'internal_chat_home',
      params: { accountId: accountId.value },
    });
    return;
  }
  if (!chatOn.value || member.value.persona !== NEWS_PERSONA) return;
  shownNews.value = {
    notifications: [...news.notifications.value],
    release: news.release.value,
  };
  news.markSeen();
};
watch(() => route.params.persona, open, { immediate: true });
</script>

<template>
  <AiChatPanel
    v-if="member && chatOn"
    :key="member.persona"
    :member="member"
    :alert-count="alertCounts?.[member.persona] || 0"
    :news="shownNews"
    :team="aiTeam.members"
    :locks="aiTeam.locks || {}"
    :question="question"
    @asked="clearQuestion"
  />
  <div
    v-else-if="member"
    data-test="chat-off"
    class="flex flex-col items-center justify-center flex-1 gap-3 p-8 text-center"
  >
    <AgentAvatar :member="member" :size="64" />
    <p class="text-base font-medium text-n-slate-12">{{ member.name }}</p>
    <p class="max-w-sm text-sm text-n-slate-11">{{ offReason }}</p>
    <router-link v-if="action" :to="action.to">
      <Button :label="action.label" size="sm" />
    </router-link>
  </div>
</template>
