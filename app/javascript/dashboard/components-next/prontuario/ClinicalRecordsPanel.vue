<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import ClinicalRecordsAPI from 'dashboard/api/clinicalRecords';
import Button from 'dashboard/components-next/button/Button.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ClinicalRecordEntry from './ClinicalRecordEntry.vue';

// The patient's electronic medical record, as the professional login sees it:
// the timeline of entries (finalized ones and their own drafts) and a new
// entry from a template, tied to the appointment it was opened from.
const props = defineProps({
  patientId: { type: [Number, String], required: true },
  appointmentId: { type: [Number, String], default: null },
});

const { t } = useI18n();
const records = ref(null);
const templates = ref([]);
const templateId = ref('');
const error = ref(false);
const creating = ref(false);

const templateOptions = computed(() =>
  templates.value.map(template => ({
    value: template.id,
    label: `${template.name} · ${t(`CLINICAL_RECORD.KINDS.${template.kind}`)}`,
  }))
);

const fetchRecords = async () => {
  error.value = false;
  records.value = null;
  try {
    const { data } = await ClinicalRecordsAPI.list(props.patientId);
    records.value = data.payload;
    templates.value = data.templates;
    templateId.value = data.templates[0]?.id ?? '';
  } catch {
    error.value = true;
  }
};
watch(() => props.patientId, fetchRecords, { immediate: true });

const createRecord = async () => {
  creating.value = true;
  try {
    const { data } = await ClinicalRecordsAPI.create({
      patient_id: props.patientId,
      template_id: templateId.value,
      appointment_id: props.appointmentId || undefined,
    });
    records.value = [data.payload, ...records.value];
  } catch (requestError) {
    useAlert(
      requestError.response?.data?.message || t('CLINICAL_RECORD.ENTRY.ERROR')
    );
  } finally {
    creating.value = false;
  }
};

const replace = record => {
  records.value = records.value.map(item =>
    item.id === record.id ? record : item
  );
};
const remove = id => {
  records.value = records.value.filter(item => item.id !== id);
};
</script>

<template>
  <section class="flex flex-col gap-3">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div class="flex flex-col">
        <h2 class="m-0 text-sm font-medium text-n-slate-12">
          {{ t('CLINICAL_RECORD.PANEL.TITLE') }}
        </h2>
        <span class="text-xs text-n-slate-11">
          {{ t('CLINICAL_RECORD.PANEL.AUDIT_NOTE') }}
        </span>
      </div>
      <div v-if="templates.length" class="flex flex-wrap items-center gap-2">
        <Select v-model="templateId" :options="templateOptions" />
        <Button
          :label="t('CLINICAL_RECORD.PANEL.NEW')"
          icon="i-lucide-plus"
          size="sm"
          :is-loading="creating"
          :disabled="!templateId"
          @click="createRecord"
        />
      </div>
    </div>
    <p v-if="error" class="m-0 text-sm text-n-ruby-11">
      {{ t('CLINICAL_RECORD.PANEL.ERROR') }}
    </p>
    <Spinner v-else-if="!records" class="self-center my-4" />
    <template v-else>
      <p v-if="!templates.length" class="m-0 text-sm text-n-slate-11">
        {{ t('CLINICAL_RECORD.PANEL.NO_TEMPLATES') }}
      </p>
      <p v-if="!records.length" class="m-0 text-sm text-n-slate-11">
        {{ t('CLINICAL_RECORD.PANEL.EMPTY') }}
      </p>
      <ClinicalRecordEntry
        v-for="record in records"
        :key="record.id"
        :record="record"
        @updated="replace"
        @removed="remove"
      />
    </template>
  </section>
</template>
