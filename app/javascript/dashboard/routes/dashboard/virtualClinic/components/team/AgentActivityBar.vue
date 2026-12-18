<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import AgentAvatar from './AgentAvatar.vue';
import { runsFor } from '../../activityStore';

// "What the agents are doing" (T01c), above the box to write: the faces and
// names of who is working, the current step and, folded under ⌄, every step
// with its time and the Stop button. Only label keys come from the server.
const props = defineProps({
  // The conversation with an AI teammate (`virtual_clinic_threads.id`).
  threadId: { type: Number, default: null },
  // The teammates of the config, for names and faces.
  team: { type: Array, default: () => [] },
  stopping: { type: Boolean, default: false },
});
const emit = defineEmits(['stop', 'retry']);

const { t } = useI18n();
const open = ref(false);

const run = computed(() =>
  props.threadId ? runsFor('ai_thread', props.threadId).at(-1) || null : null
);
const steps = computed(() => run.value?.steps || []);
const current = computed(() => steps.value.at(-1) || null);

const memberOf = key =>
  props.team.find(member => member.persona === key) || {
    persona: key,
    name: key,
  };
// Who works on it, in the order they joined: "Helena e Clara".
const agents = computed(() =>
  [...new Set(steps.value.map(step => step.agent_key))].map(memberOf)
);
const names = computed(() => {
  const list = agents.value.map(agent => agent.name);
  if (list.length <= 1) return list[0] || '';
  if (list.length === 2) {
    return t('AURIS_AGENTS.ACTIVITY.TWO', { first: list[0], second: list[1] });
  }
  return t('AURIS_AGENTS.ACTIVITY.MANY', {
    first: list[0],
    second: list[1],
    count: list.length - 2,
  });
});

const label = step =>
  step?.label_key
    ? t(step.label_key, step.label_args || {})
    : t('AURIS_AGENTS.ACTIVITY.WORKING');
const currentText = computed(() => {
  if (run.value?.state === 'stopped') return t('AURIS_AGENTS.ACTIVITY.STOPPED');
  if (run.value?.state === 'failed') return t('AURIS_AGENTS.ACTIVITY.FAILED');
  if (run.value?.state === 'done') return t('AURIS_AGENTS.ACTIVITY.DONE');
  return label(current.value);
});
const running = computed(() => run.value?.state === 'running');
const waiting = computed(
  () => running.value && current.value?.state === 'waiting_approval'
);

const seconds = step =>
  step.finished_at
    ? t('AURIS_AGENTS.ACTIVITY.SECONDS', {
        count: Math.max(1, Math.round(step.finished_at - step.started_at)),
      })
    : '…';
</script>

<template>
  <div
    v-if="run"
    class="w-full max-w-4xl px-4 pb-2 mx-auto"
    data-test="agent-activity"
  >
    <div class="flex flex-col border rounded-xl border-n-weak bg-n-solid-2">
      <button
        type="button"
        class="flex items-center gap-2 px-3 py-2 text-left"
        :aria-expanded="open"
        @click="open = !open"
      >
        <span class="flex -space-x-2 shrink-0">
          <AgentAvatar
            v-for="agent in agents"
            :key="agent.persona"
            :member="agent"
            :size="24"
            class="ring-2 ring-n-solid-2"
          />
        </span>
        <span class="text-sm font-medium shrink-0 text-n-brand">
          {{ names }}
        </span>
        <span
          class="flex-1 text-sm truncate"
          :class="run.state === 'failed' ? 'text-n-ruby-11' : 'text-n-slate-12'"
          aria-live="polite"
          data-test="activity-text"
        >
          {{ currentText
          }}<Icon
            v-if="running"
            icon="i-lucide-ellipsis"
            class="inline-block align-middle size-4 animate-pulse"
          />
        </span>
        <Icon
          :icon="open ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'"
          class="size-4 shrink-0 text-n-slate-10"
        />
      </button>

      <div
        v-if="open"
        class="flex flex-col gap-1 px-3 pb-2 ml-3 border-l border-n-weak"
        data-test="activity-steps"
      >
        <span
          v-for="step in steps"
          :key="step.step_id"
          class="flex items-center gap-2 pl-3 text-xs text-n-slate-11"
        >
          <Icon
            :icon="
              step.finished_at ? 'i-lucide-check' : 'i-lucide-loader-circle'
            "
            class="size-3.5 shrink-0"
            :class="
              step.finished_at ? 'text-n-teal-10' : 'animate-spin text-n-brand'
            "
          />
          <span class="flex-1 truncate">
            {{ memberOf(step.agent_key).name }} · {{ label(step) }}
          </span>
          <span class="shrink-0 text-n-slate-10">{{ seconds(step) }}</span>
        </span>
        <span v-if="running" class="flex justify-end pt-1">
          <Button
            :label="t('VIRTUAL_CLINIC.CHAT.STOP')"
            icon="i-lucide-square"
            ruby
            size="xs"
            :is-loading="stopping"
            data-test="activity-stop"
            @click="emit('stop')"
          />
        </span>
      </div>

      <p
        v-if="waiting"
        class="px-3 pb-2 text-xs text-n-amber-11"
        data-test="activity-waiting"
      >
        {{ t('AURIS_AGENTS.ACTIVITY.WAITING_HINT') }}
      </p>
      <button
        v-if="run.state === 'failed'"
        type="button"
        class="px-3 pb-2 text-xs text-left underline text-n-slate-11"
        data-test="activity-retry"
        @click="emit('retry')"
      >
        {{ t('AURIS_AGENTS.ACTIVITY.RETRY') }}
      </button>
    </div>
  </div>
</template>
