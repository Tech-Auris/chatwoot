<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import Button from 'dashboard/components-next/button/Button.vue';

// A routine the AI proposed (`criar_rotina`): agent, when and what it does.
// Nothing is saved until the person confirms here.
const props = defineProps({
  proposal: { type: Object, required: true },
});

const { t } = useI18n();
const state = ref('');
const error = ref('');

const confirm = async () => {
  state.value = 'saving';
  error.value = '';
  try {
    const { agent_key, prompt, trigger_type, schedule, event_key, silent } =
      props.proposal;
    await VirtualClinicAPI.createRoutine({
      agent_key,
      prompt,
      trigger_type,
      schedule,
      event_key,
      silent,
    });
    state.value = 'created';
  } catch (e) {
    state.value = '';
    error.value =
      e.response?.data?.message || t('VIRTUAL_CLINIC.ROUTINES.CREATE_ERROR');
  }
};
</script>

<template>
  <div
    class="flex flex-col gap-1 p-3 mt-2 border rounded-xl border-n-weak bg-n-solid-2"
    data-routine-proposal
  >
    <p class="text-xs font-medium text-n-slate-11">
      {{ t('VIRTUAL_CLINIC.ROUTINES.PROPOSAL', { name: proposal.agent_name }) }}
    </p>
    <p class="text-sm text-n-slate-12">{{ proposal.prompt }}</p>
    <p class="text-xs text-n-slate-11">
      {{ proposal.description }}
      <span v-if="proposal.silent">
        · {{ t('VIRTUAL_CLINIC.ROUTINES.SILENT') }}
      </span>
    </p>
    <p v-if="error" class="text-xs text-n-ruby-11">{{ error }}</p>
    <p v-if="state === 'created'" class="text-xs font-medium text-n-teal-11">
      {{ t('VIRTUAL_CLINIC.ROUTINES.CREATED') }}
    </p>
    <Button
      v-else
      class="self-start mt-1"
      size="xs"
      icon="i-lucide-calendar-check"
      :label="t('VIRTUAL_CLINIC.ROUTINES.CONFIRM')"
      :is-loading="state === 'saving'"
      @click="confirm"
    />
  </div>
</template>
