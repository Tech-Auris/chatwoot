<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useEmitter } from 'dashboard/composables/emitter';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import Button from 'dashboard/components-next/button/Button.vue';
import LockedButton from './LockedButton.vue';

// The routines of the AI team (Padrão plan): what each one does, when, what
// it cost so far, and every run (the silent ones too). Routines are created
// by asking a teammate in the chat and confirming its card.
const props = defineProps({
  aiTeam: { type: Object, required: true },
  locks: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const routines = ref([]);
const runs = ref([]);
const openRuns = ref(null);

const locked = computed(() => props.locks.routines === true);
const nameOf = key =>
  props.aiTeam.members?.find(member => member.persona === key)?.name || key;
const money = value =>
  new Intl.NumberFormat('en-US', {
    style: 'currency',
    currency: 'USD',
    maximumFractionDigits: 4,
  }).format(value || 0);
const when = seconds =>
  seconds ? new Date(seconds * 1000).toLocaleString() : '—';

const load = async () => {
  const { data } = await VirtualClinicAPI.getRoutines();
  routines.value = data.routines;
};

const loadRuns = async routine => {
  openRuns.value = openRuns.value === routine.id ? null : routine.id;
  if (!openRuns.value) return;
  const { data } = await VirtualClinicAPI.getRuns({ routine_id: routine.id });
  runs.value = data.runs;
};

const setStatus = async (routine, status) => {
  await VirtualClinicAPI.setRoutineStatus(routine.id, status);
  await load();
};

const remove = async routine => {
  await VirtualClinicAPI.deleteRoutine(routine.id);
  await load();
};

const stopRun = async run => {
  const { data } = await VirtualClinicAPI.stopRun(run.id);
  Object.assign(run, data);
};

useEmitter('virtualClinicRunUpdated', run => {
  const shown = runs.value.find(item => item.id === run.id);
  if (shown) Object.assign(shown, run);
  if (run.routine_id) load();
});

onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-4">
    <div class="flex items-center gap-2">
      <p class="flex-1 text-sm text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.HUB.ROUTINES.ABOUT') }}
      </p>
      <LockedButton
        v-if="locked"
        feature="routines"
        locked
        :label="t('VIRTUAL_CLINIC.HUB.ROUTINES.UNLOCK')"
      />
    </div>

    <p v-if="!routines.length" class="text-sm text-n-slate-10" data-empty>
      {{ t('VIRTUAL_CLINIC.HUB.ROUTINES.EMPTY') }}
    </p>
    <article
      v-for="routine in routines"
      :key="routine.id"
      class="flex flex-col gap-2 p-3 rounded-xl bg-n-alpha-1"
      data-routine
    >
      <div class="flex items-start gap-3">
        <div class="flex flex-col flex-1 min-w-0 gap-0.5">
          <span class="text-sm font-medium text-n-slate-12">
            {{ nameOf(routine.agent_key) }} · {{ routine.description }}
          </span>
          <p class="text-sm text-n-slate-12">{{ routine.prompt }}</p>
          <p class="text-xs text-n-slate-10">
            {{ t(`VIRTUAL_CLINIC.HUB.ROUTINES.STATUS.${routine.status.toUpperCase()}`) }}
            <template v-if="routine.next_run_at">
              · {{ t('VIRTUAL_CLINIC.HUB.ROUTINES.NEXT', { when: when(routine.next_run_at) }) }}
            </template>
            · {{ t('VIRTUAL_CLINIC.HUB.ROUTINES.COST', { cost: money(routine.cost_usd), runs: routine.runs_count }) }}
            <template v-if="routine.silent">
              · {{ t('VIRTUAL_CLINIC.ROUTINES.SILENT') }}
            </template>
          </p>
        </div>
        <Button
          v-if="routine.status === 'active'"
          icon="i-lucide-pause"
          variant="ghost"
          size="xs"
          :disabled="locked"
          :title="t('VIRTUAL_CLINIC.HUB.ROUTINES.PAUSE')"
          data-pause
          @click="setStatus(routine, 'paused')"
        />
        <Button
          v-else-if="routine.status === 'paused'"
          icon="i-lucide-play"
          variant="ghost"
          size="xs"
          :disabled="locked"
          :title="t('VIRTUAL_CLINIC.HUB.ROUTINES.RESUME')"
          data-resume
          @click="setStatus(routine, 'active')"
        />
        <Button
          icon="i-lucide-history"
          variant="ghost"
          size="xs"
          :title="t('VIRTUAL_CLINIC.HUB.ROUTINES.HISTORY')"
          data-runs
          @click="loadRuns(routine)"
        />
        <Button
          icon="i-lucide-trash-2"
          variant="ghost"
          color="ruby"
          size="xs"
          :disabled="locked"
          @click="remove(routine)"
        />
      </div>
      <ul v-if="openRuns === routine.id" class="flex flex-col gap-1 pl-2 border-l border-n-weak">
        <li v-if="!runs.length" class="text-xs text-n-slate-10">
          {{ t('VIRTUAL_CLINIC.HUB.ROUTINES.NO_RUNS') }}
        </li>
        <li v-for="run in runs" :key="run.id" class="text-xs text-n-slate-11" data-run>
          {{ when(run.started_at) }} ·
          {{ t(`VIRTUAL_CLINIC.HUB.RUNS.STATUS.${run.status.toUpperCase()}`) }}
          · {{ money(run.cost_usd) }}
          <button
            v-if="run.status === 'running'"
            type="button"
            class="ml-1 font-medium underline text-n-ruby-11"
            data-stop-run
            @click="stopRun(run)"
          >
            {{ t('VIRTUAL_CLINIC.CHAT.STOP') }}
          </button>
          <span v-if="run.result" class="block truncate text-n-slate-10">{{ run.result }}</span>
        </li>
      </ul>
    </article>
  </div>
</template>
