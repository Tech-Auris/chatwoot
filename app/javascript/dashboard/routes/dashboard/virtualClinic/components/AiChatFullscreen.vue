<script setup>
import { computed, onMounted } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import AiChatPanel from './AiChatPanel.vue';
import { useVirtualClinicConfig } from '../composables/useVirtualClinicConfig';

// The chat with an AI teammate taking the whole internal chat area, like a
// chat with a person. Whoever can't talk to the team goes back to the map,
// where the teammate's ⓘ says why.
const route = useRoute();
const router = useRouter();
const { configs, load } = useVirtualClinicConfig();
const alertCounts = useMapGetter('virtualClinic/getAlertCounts');

const accountId = computed(() => route.params.accountId);
const aiTeam = computed(() => configs.value[accountId.value] || null);
const member = computed(() =>
  aiTeam.value?.chat_enabled
    ? aiTeam.value.members.find(m => m.persona === route.params.persona)
    : null
);

const backToPanel = () =>
  router.push({
    name: 'virtual_clinic_index',
    params: { accountId: accountId.value },
    query: { member: route.params.persona },
  });

const close = () =>
  router.push({
    name: 'internal_chat_home',
    params: { accountId: accountId.value },
  });

onMounted(async () => {
  await load(accountId.value);
  if (!member.value) backToPanel();
});
</script>

<template>
  <AiChatPanel
    v-if="member"
    :key="member.persona"
    :member="member"
    :alert-count="alertCounts?.[member.persona] || 0"
    :team="aiTeam.members"
    fullscreen
    @toggle-fullscreen="backToPanel"
    @close="close"
  />
</template>
