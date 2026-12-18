<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import Button from 'dashboard/components-next/button/Button.vue';

// A write an AI teammate asked for (T10): what changes, on whom and why.
// Nothing is done until the person approves; Edit opens the fields and the
// approval holds for the edited version. Shown in the chat and in
// "Aguardando aprovação".
const props = defineProps({
  action: { type: Object, required: true },
  agentName: { type: String, default: '' },
});
const emit = defineEmits(['decided']);

const { t } = useI18n();
const editing = ref(false);
const busy = ref(false);
const error = ref('');
const edits = ref({});

const pending = computed(() => props.action.status === 'pending');
const STATUS_CLASS = {
  executed: 'text-n-teal-11',
  refused: 'text-n-slate-11',
  discarded: 'text-n-slate-11',
  failed: 'text-n-ruby-11',
};

const startEdit = () => {
  edits.value = Object.fromEntries(
    props.action.fields.map(field => [field, props.action.params[field] ?? ''])
  );
  editing.value = true;
};

const decide = async request => {
  busy.value = true;
  error.value = '';
  try {
    const { data } = await request();
    editing.value = false;
    emit('decided', data);
  } catch (e) {
    error.value = e.response?.data?.error || t('VIRTUAL_CLINIC.ACTIONS.ERROR');
  } finally {
    busy.value = false;
  }
};

const approve = () =>
  decide(() =>
    VirtualClinicAPI.approvePendingAction(
      props.action.id,
      props.action.token,
      editing.value ? edits.value : undefined
    )
  );
const refuse = () =>
  decide(() =>
    VirtualClinicAPI.refusePendingAction(props.action.id, props.action.token)
  );
</script>

<template>
  <div
    class="flex flex-col gap-1.5 p-3 mt-2 border rounded-xl border-n-amber-6 bg-n-amber-2"
    data-pending-action
  >
    <p class="text-xs font-medium text-n-amber-11">
      {{ t('VIRTUAL_CLINIC.ACTIONS.ASKS', { name: agentName || action.agent_key }) }}
    </p>
    <p class="text-sm font-medium text-n-slate-12" data-summary>
      {{ action.summary }}
    </p>
    <p class="text-xs text-n-slate-11">{{ action.target }}</p>
    <p v-if="action.reason" class="text-xs text-n-slate-11">
      {{ t('VIRTUAL_CLINIC.ACTIONS.WHY', { reason: action.reason }) }}
    </p>
    <div v-if="editing" class="flex flex-col gap-1.5" data-edit-fields>
      <label
        v-for="field in action.fields"
        :key="field"
        class="flex flex-col gap-0.5 text-xs text-n-slate-11"
      >
        {{ field }}
        <input
          v-model="edits[field]"
          class="px-2 py-1 text-sm border rounded-lg border-n-weak bg-n-solid-1 text-n-slate-12"
          :data-field="field"
        />
      </label>
    </div>
    <p v-if="error" class="text-xs text-n-ruby-11">{{ error }}</p>
    <div v-if="pending" class="flex flex-wrap gap-2 pt-1">
      <Button
        size="xs"
        :label="t('VIRTUAL_CLINIC.ACTIONS.APPROVE')"
        :is-loading="busy"
        data-approve
        @click="approve"
      />
      <Button
        v-if="!editing && action.fields.length"
        size="xs"
        variant="faded"
        :label="t('VIRTUAL_CLINIC.ACTIONS.EDIT')"
        data-edit
        @click="startEdit"
      />
      <Button
        size="xs"
        variant="faded"
        color="ruby"
        :label="t('VIRTUAL_CLINIC.ACTIONS.REFUSE')"
        :disabled="busy"
        data-refuse
        @click="refuse"
      />
    </div>
    <p
      v-else
      class="text-xs font-medium"
      :class="STATUS_CLASS[action.status]"
      data-status
    >
      {{ t(`VIRTUAL_CLINIC.ACTIONS.STATUS.${action.status.toUpperCase()}`) }}
      <template v-if="action.edited">· {{ t('VIRTUAL_CLINIC.ACTIONS.EDITED') }}</template>
      <template v-if="action.error">· {{ action.error }}</template>
    </p>
  </div>
</template>
