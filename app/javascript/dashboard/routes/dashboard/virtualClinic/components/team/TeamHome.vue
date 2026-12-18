<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import AgentAvatar from './AgentAvatar.vue';

// The middle of the Equipe screen with no conversation open: who of the
// team is online and which AI teammates are there to talk to.
const props = defineProps({
  members: { type: Array, default: () => [] },
});

const { t } = useI18n();
const people = useMapGetter('agents/getNonInternalAgents');
const currentUserId = useMapGetter('getCurrentUserID');

const online = computed(() =>
  (people.value || []).filter(
    person =>
      !person.is_ai_user &&
      person.id !== currentUserId.value &&
      person.availability_status !== 'offline'
  )
);
const agents = computed(() =>
  props.members.filter(member => member.chat_access)
);
</script>

<template>
  <div
    class="flex flex-col items-center justify-center h-full gap-6 p-6 bg-n-solid-1"
    data-test="team-home"
  >
    <div class="flex flex-col items-center gap-1 text-center">
      <h2 class="text-lg font-semibold text-n-slate-12">
        {{ t('VIRTUAL_CLINIC.TEAM.HOME.TITLE') }}
      </h2>
      <p class="text-sm text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.TEAM.HOME.SUBTITLE') }}
      </p>
    </div>
    <section
      v-if="agents.length"
      class="flex flex-col w-full max-w-md gap-2 p-4 border rounded-xl border-n-weak bg-n-solid-2"
    >
      <h3 class="text-xs font-medium text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.TEAM.HOME.AGENTS', { count: agents.length }) }}
      </h3>
      <div class="flex flex-wrap gap-3">
        <span
          v-for="member in agents"
          :key="member.persona"
          class="flex items-center gap-2 text-sm text-n-slate-12"
        >
          <AgentAvatar :member="member" :size="28" />
          {{ member.name }}
          <span class="text-xs text-n-slate-11">{{ member.title }}</span>
        </span>
      </div>
    </section>
    <section
      class="flex flex-col w-full max-w-md gap-2 p-4 border rounded-xl border-n-weak bg-n-solid-2"
    >
      <h3 class="text-xs font-medium text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.TEAM.HOME.ONLINE', { count: online.length }) }}
      </h3>
      <div v-if="online.length" class="flex flex-wrap gap-3">
        <span
          v-for="person in online"
          :key="person.id"
          class="flex items-center gap-2 text-sm text-n-slate-12"
        >
          <Avatar
            :name="person.name"
            :src="person.thumbnail || ''"
            :status="person.availability_status"
            :size="28"
            rounded-full
          />
          {{ person.name }}
        </span>
      </div>
      <p v-else class="text-sm text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.TEAM.HOME.NOBODY_ONLINE') }}
      </p>
    </section>
  </div>
</template>
