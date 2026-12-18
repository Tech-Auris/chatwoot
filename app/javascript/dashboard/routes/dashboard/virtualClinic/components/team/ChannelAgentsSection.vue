<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import AgentAvatar from './AgentAvatar.vue';
import LockedButton from '../hub/LockedButton.vue';
import { useChannelAgents } from '../../composables/useChannelAgents';

// The AI teammates of an internal chat channel (T16), in the channel
// settings. Everyone in the channel sees who is there; administrators of the
// account or of the channel add and remove them. Adding is Padrão: on Free the
// button shows a padlock and opens the invitation to the plan.
const props = defineProps({
  channel: { type: Object, required: true },
  // The teammates of the clinic (config `ai_team.members`).
  team: { type: Array, default: () => [] },
  canManage: { type: Boolean, default: false },
  locked: { type: Boolean, default: false },
});

const { t } = useI18n();
const { load, add, remove, agentsOf } = useChannelAgents();
const saving = ref(null);

const inChannel = computed(() => agentsOf(props.channel.id));
const inChannelKeys = computed(() => inChannel.value.map(a => a.agent_key));
const available = computed(() =>
  props.team.filter(member => !inChannelKeys.value.includes(member.persona))
);
// The look of each teammate comes from the team config (the face on the map).
const memberOf = agent =>
  props.team.find(member => member.persona === agent.agent_key) || {
    persona: agent.agent_key,
    name: agent.name,
    avatar: agent.avatar,
    origin: agent.origin,
  };

const run = async (key, action) => {
  saving.value = key;
  try {
    await action(props.channel.id, key);
  } catch {
    useAlert(t('INTERNAL_CHAT.AI_AGENTS.ERROR'));
  } finally {
    saving.value = null;
  }
};

onMounted(() => load(props.channel.id));
// Another admin changed the teammates (InternalChatListener sends `agent_keys`).
watch(
  () => props.channel.agent_keys,
  () => load(props.channel.id)
);
</script>

<template>
  <section class="flex flex-col gap-2" data-test="channel-agents">
    <h4 class="text-xs font-medium uppercase text-n-slate-10">
      {{ t('INTERNAL_CHAT.AI_AGENTS.TITLE') }}
    </h4>
    <p class="text-xs text-n-slate-10">
      {{ t('INTERNAL_CHAT.AI_AGENTS.ABOUT') }}
    </p>
    <div
      v-for="agent in inChannel"
      :key="agent.agent_key"
      class="flex items-center gap-2"
      data-test="channel-agent"
    >
      <AgentAvatar :member="memberOf(agent)" :size="28" />
      <span class="min-w-0 flex-1 truncate text-sm text-n-slate-12">
        {{ agent.name }}
        <span v-if="agent.title" class="text-n-slate-10">
          {{
            t('INTERNAL_CHAT.AI_AGENTS.TITLE_SEPARATOR', { title: agent.title })
          }}
        </span>
      </span>
      <span
        class="rounded bg-n-alpha-2 px-1.5 py-0.5 text-[10px] font-medium text-n-slate-11"
      >
        {{ t('INTERNAL_CHAT.AI_AGENTS.AI_BADGE') }}
      </span>
      <LockedButton
        v-if="canManage"
        feature="channel_agents"
        icon="i-lucide-x"
        variant="ghost"
        size="xs"
        :title="t('INTERNAL_CHAT.AI_AGENTS.REMOVE')"
        :disabled="saving === agent.agent_key"
        data-test="remove-agent"
        @click="run(agent.agent_key, remove)"
      />
    </div>
    <p v-if="!inChannel.length" class="text-sm text-n-slate-10">
      {{ t('INTERNAL_CHAT.AI_AGENTS.EMPTY') }}
    </p>
    <template v-if="canManage">
      <div
        v-for="member in available"
        :key="member.persona"
        class="flex items-center gap-2 opacity-80"
        data-test="available-agent"
      >
        <AgentAvatar :member="member" :size="28" />
        <span class="min-w-0 flex-1 truncate text-sm text-n-slate-11">
          {{ member.name }}
        </span>
        <LockedButton
          feature="channel_agents"
          :locked="locked"
          icon="i-lucide-plus"
          variant="faded"
          size="xs"
          :label="t('INTERNAL_CHAT.AI_AGENTS.ADD')"
          :disabled="saving === member.persona"
          data-test="add-agent"
          @click="run(member.persona, add)"
        />
      </div>
    </template>
  </section>
</template>
