<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useEmitter } from 'dashboard/composables/emitter';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import LockedButton from './LockedButton.vue';

// The background tasks of this person (Padrão plan): long requests a
// teammate runs on its own. Each one has a status and can be stopped while
// it runs; the answer lands in the chat with that teammate.
const props = defineProps({
  aiTeam: { type: Object, required: true },
  locks: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const tasks = ref([]);

const locked = computed(() => props.locks.tasks === true);
const nameOf = key =>
  props.aiTeam.members?.find(member => member.persona === key)?.name || key;
const when = seconds =>
  seconds ? new Date(seconds * 1000).toLocaleString() : '—';
const STATUS_CLASS = {
  running: 'text-n-blue-11',
  done: 'text-n-teal-11',
  cancelled: 'text-n-slate-11',
  failed: 'text-n-ruby-11',
};

const load = async () => {
  const { data } = await VirtualClinicAPI.getRuns({ kind: 'task' });
  tasks.value = data.runs;
};

const stop = async task => {
  const { data } = await VirtualClinicAPI.stopRun(task.id);
  Object.assign(task, data);
};

useEmitter('virtualClinicRunUpdated', run => {
  if (run.kind !== 'task') return;
  const shown = tasks.value.find(item => item.id === run.id);
  if (shown) Object.assign(shown, run);
  else tasks.value.unshift(run);
});

onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-3">
    <div class="flex items-start justify-between gap-3">
      <p class="text-sm text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.HUB.TASKS.ABOUT') }}
      </p>
      <LockedButton
        v-if="locked"
        :locked="locked"
        :label="t('VIRTUAL_CLINIC.HUB.TASKS.UNLOCK')"
        feature="tasks"
      />
    </div>
    <p v-if="!tasks.length" class="text-sm text-n-slate-10" data-empty>
      {{ t('VIRTUAL_CLINIC.HUB.TASKS.EMPTY') }}
    </p>
    <ul class="flex flex-col gap-2">
      <li
        v-for="task in tasks"
        :key="task.id"
        class="flex flex-col gap-1 p-3 border rounded-xl border-n-weak"
        data-task
      >
        <div class="flex items-center justify-between gap-2 text-xs">
          <span class="text-n-slate-11">
            {{ nameOf(task.agent_key) }} · {{ when(task.started_at) }}
          </span>
          <span class="flex items-center gap-2">
            <span :class="STATUS_CLASS[task.status]" data-status>
              {{ t(`VIRTUAL_CLINIC.HUB.RUNS.STATUS.${task.status.toUpperCase()}`) }}
            </span>
            <button
              v-if="task.status === 'running'"
              type="button"
              class="font-medium underline text-n-ruby-11"
              data-stop-task
              @click="stop(task)"
            >
              {{ t('VIRTUAL_CLINIC.CHAT.STOP') }}
            </button>
          </span>
        </div>
        <p class="text-sm text-n-slate-12">{{ task.prompt }}</p>
        <p v-if="task.result" class="text-xs truncate text-n-slate-10">
          {{ task.result }}
        </p>
      </li>
    </ul>
  </div>
</template>
