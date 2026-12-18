<script setup>
import { computed, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import AiChatPanel from './AiChatPanel.vue';
import { useVirtualClinicConfig } from '../composables/useVirtualClinicConfig';
import { useHelenaNews } from '../composables/useHelenaNews';

// The chat with an AI teammate, taking the whole internal chat area like a
// chat with a person. Whoever can't talk to the team goes back to the map,
// where the teammate's ⓘ says why.
const NEWS_PERSONA = 'manager';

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
      m => m.persona === route.params.persona && m.chat_enabled
    ) || null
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
      name: 'virtual_clinic_index',
      params: { accountId: accountId.value },
      query: { member: route.params.persona },
    });
    return;
  }
  if (member.value.persona !== NEWS_PERSONA) return;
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
    v-if="member"
    :key="member.persona"
    :member="member"
    :alert-count="alertCounts?.[member.persona] || 0"
    :news="shownNews"
    :team="aiTeam.members"
    :locks="aiTeam.locks || {}"
    :question="question"
    @asked="clearQuestion"
  />
</template>
