<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { format } from 'date-fns';
import { useAlert } from 'dashboard/composables';
import ClinicalRecordsAPI from 'dashboard/api/clinicalRecords';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import {
  SCALE_VALUES,
  isFormKind,
  toRecordForm,
  toRecordPayload,
} from 'shared/helpers/clinicalRecordHelper';

// One entry of the electronic medical record. The author's draft is edited
// here (answers per template field, or the text, plus CID-10 diagnoses) and
// finalized; a finalized entry is read only and takes addenda.
const props = defineProps({
  record: { type: Object, required: true },
});
const emit = defineEmits(['updated', 'removed']);

const { t } = useI18n();
const form = ref(toRecordForm(props.record));
const addendum = ref('');
const saving = ref(false);
const finalizeDialog = ref(null);
const discardDialog = ref(null);

watch(
  () => props.record,
  record => {
    form.value = toRecordForm(record);
  }
);

const editable = computed(
  () => props.record.status === 'draft' && props.record.own
);
const isForm = computed(() => isFormKind(props.record.kind));
const scaleOptions = SCALE_VALUES.map(value => ({
  value: String(value),
  label: String(value),
}));
const choiceOptions = field =>
  (field.options || []).map(option => ({ value: option, label: option }));

const when = iso => format(new Date(iso), 'dd/MM/yyyy HH:mm');
const answerOf = field => {
  const value = props.record.answers?.[field.key];
  if (value === undefined || value === null || value === '') {
    return t('CLINICAL_RECORD.ENTRY.NO_ANSWER');
  }
  if (field.type === 'date')
    return format(new Date(`${value}T00:00`), 'dd/MM/yyyy');
  return String(value);
};

const run = async (request, message) => {
  saving.value = true;
  try {
    const { data } = await request();
    if (data?.payload) emit('updated', data.payload);
    if (message) useAlert(message);
    return true;
  } catch (error) {
    useAlert(
      error.response?.data?.message ||
        error.response?.data?.error ||
        t('CLINICAL_RECORD.ENTRY.ERROR')
    );
    return false;
  } finally {
    saving.value = false;
  }
};

const save = () =>
  run(
    () => ClinicalRecordsAPI.save(props.record.id, toRecordPayload(form.value)),
    t('CLINICAL_RECORD.ENTRY.SAVED')
  );

const finalize = async () => {
  const saved = await run(() =>
    ClinicalRecordsAPI.save(props.record.id, toRecordPayload(form.value))
  );
  if (saved) {
    await run(
      () => ClinicalRecordsAPI.finalize(props.record.id),
      t('CLINICAL_RECORD.ENTRY.FINALIZED_ALERT')
    );
  }
  finalizeDialog.value.close();
};

const discard = async () => {
  const done = await run(() => ClinicalRecordsAPI.delete(props.record.id));
  discardDialog.value.close();
  if (done) emit('removed', props.record.id);
};

const addAddendum = async () => {
  const done = await run(
    () => ClinicalRecordsAPI.addendum(props.record.id, addendum.value.trim()),
    t('CLINICAL_RECORD.ENTRY.ADDENDUM_SAVED')
  );
  if (done) addendum.value = '';
};

const addDiagnosis = () => {
  form.value.diagnoses.push({ code: '', description: '' });
};
const removeDiagnosis = index => {
  form.value.diagnoses.splice(index, 1);
};
</script>

<template>
  <article
    class="flex flex-col gap-4 p-4 rounded-lg outline outline-1 outline-n-weak"
  >
    <header class="flex flex-wrap items-start justify-between gap-2">
      <div class="flex flex-col">
        <h3 class="m-0 text-sm font-semibold text-n-slate-12">
          {{ record.title }}
          <span class="font-normal text-n-slate-11">
            · {{ t(`CLINICAL_RECORD.KINDS.${record.kind}`) }}
          </span>
        </h3>
        <span class="text-xs text-n-slate-11">
          {{
            t('CLINICAL_RECORD.ENTRY.BY', {
              name: record.professional_name,
              date: when(record.created_at),
            })
          }}
        </span>
      </div>
      <span
        class="px-2 text-xs font-medium leading-5 rounded"
        :class="
          record.status === 'draft'
            ? 'bg-n-amber-3 text-n-amber-11'
            : 'bg-n-teal-3 text-n-teal-11'
        "
      >
        {{
          record.status === 'draft'
            ? t('CLINICAL_RECORD.ENTRY.DRAFT')
            : t('CLINICAL_RECORD.ENTRY.FINALIZED_AT', {
                date: when(record.finalized_at),
              })
        }}
      </span>
    </header>

    <template v-if="editable">
      <template v-if="isForm">
        <div v-for="field in record.fields" :key="field.key">
          <TextArea
            v-if="field.type === 'text'"
            v-model="form.answers[field.key]"
            :label="field.label"
            :max-length="10000"
            auto-height
          />
          <div v-else class="flex flex-col gap-1">
            <span class="text-sm font-medium text-n-slate-12">
              {{ field.label }}
            </span>
            <Select
              v-if="field.type === 'choice'"
              v-model="form.answers[field.key]"
              :options="choiceOptions(field)"
            />
            <Select
              v-else-if="field.type === 'scale'"
              v-model="form.answers[field.key]"
              :options="scaleOptions"
            />
            <Input v-else v-model="form.answers[field.key]" type="date" />
          </div>
        </div>
      </template>
      <TextArea
        v-else
        v-model="form.text"
        :label="t('CLINICAL_RECORD.ENTRY.TEXT')"
        :max-length="20000"
        min-height="10rem"
        max-height="30rem"
        auto-height
      />

      <section class="flex flex-col gap-2">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('CLINICAL_RECORD.ENTRY.DIAGNOSES') }}
        </span>
        <div
          v-for="(diagnosis, index) in form.diagnoses"
          :key="index"
          class="flex flex-wrap items-end gap-2"
        >
          <Input
            v-model="diagnosis.code"
            class="w-28"
            :placeholder="t('CLINICAL_RECORD.ENTRY.CODE')"
          />
          <Input
            v-model="diagnosis.description"
            class="flex-grow"
            :placeholder="t('CLINICAL_RECORD.ENTRY.DESCRIPTION')"
          />
          <Button
            :label="t('CLINICAL_RECORD.ENTRY.REMOVE')"
            variant="ghost"
            color="slate"
            size="sm"
            @click="removeDiagnosis(index)"
          />
        </div>
        <Button
          class="self-start"
          :label="t('CLINICAL_RECORD.ENTRY.ADD_DIAGNOSIS')"
          icon="i-lucide-plus"
          variant="link"
          size="sm"
          @click="addDiagnosis"
        />
      </section>

      <div class="flex flex-wrap justify-end gap-2">
        <Button
          :label="t('CLINICAL_RECORD.ENTRY.DISCARD')"
          variant="ghost"
          color="ruby"
          size="sm"
          :disabled="saving"
          @click="discardDialog.open()"
        />
        <Button
          :label="t('CLINICAL_RECORD.ENTRY.SAVE')"
          variant="outline"
          size="sm"
          :is-loading="saving"
          @click="save"
        />
        <Button
          :label="t('CLINICAL_RECORD.ENTRY.FINALIZE')"
          size="sm"
          :disabled="saving"
          @click="finalizeDialog.open()"
        />
      </div>
    </template>

    <template v-else>
      <dl
        v-if="isForm"
        class="grid grid-cols-1 gap-x-3 gap-y-2 m-0 text-sm md:grid-cols-[12rem_1fr]"
      >
        <template v-for="field in record.fields" :key="field.key">
          <dt class="text-n-slate-11">{{ field.label }}</dt>
          <dd class="m-0 whitespace-pre-line text-n-slate-12">
            {{ answerOf(field) }}
          </dd>
        </template>
      </dl>
      <p v-else class="m-0 text-sm whitespace-pre-line text-n-slate-12">
        {{ record.text }}
      </p>
      <div v-if="record.diagnoses.length" class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('CLINICAL_RECORD.ENTRY.DIAGNOSES') }}
        </span>
        <span
          v-for="diagnosis in record.diagnoses"
          :key="diagnosis.code"
          class="text-sm text-n-slate-12"
        >
          {{
            [diagnosis.code, diagnosis.description].filter(Boolean).join(' · ')
          }}
        </span>
      </div>

      <section
        v-if="record.status === 'finalized'"
        class="flex flex-col gap-2 pt-3 border-t border-n-weak"
      >
        <span
          v-if="record.addenda.length"
          class="text-sm font-medium text-n-slate-12"
        >
          {{ t('CLINICAL_RECORD.ENTRY.ADDENDA') }}
        </span>
        <div
          v-for="item in record.addenda"
          :key="item.id"
          class="flex flex-col gap-1 px-3 py-2 rounded-lg bg-n-alpha-1"
        >
          <span class="text-xs text-n-slate-11">
            {{
              t('CLINICAL_RECORD.ENTRY.BY', {
                name: item.professional_name,
                date: when(item.created_at),
              })
            }}
          </span>
          <p class="m-0 text-sm whitespace-pre-line text-n-slate-12">
            {{ item.content }}
          </p>
        </div>
        <TextArea
          v-model="addendum"
          :placeholder="t('CLINICAL_RECORD.ENTRY.ADDENDUM')"
          :max-length="10000"
          auto-height
        />
        <Button
          class="self-end"
          :label="t('CLINICAL_RECORD.ENTRY.ADDENDUM_SAVE')"
          variant="outline"
          size="sm"
          :is-loading="saving"
          :disabled="!addendum.trim()"
          @click="addAddendum"
        />
      </section>
    </template>

    <Dialog
      ref="finalizeDialog"
      type="alert"
      :title="t('CLINICAL_RECORD.ENTRY.FINALIZE')"
      :description="t('CLINICAL_RECORD.ENTRY.FINALIZE_CONFIRM')"
      :confirm-button-label="t('CLINICAL_RECORD.ENTRY.FINALIZE')"
      :is-loading="saving"
      @confirm="finalize"
    />
    <Dialog
      ref="discardDialog"
      type="alert"
      :title="t('CLINICAL_RECORD.ENTRY.DISCARD')"
      :description="t('CLINICAL_RECORD.ENTRY.DISCARD_CONFIRM')"
      :confirm-button-label="t('CLINICAL_RECORD.ENTRY.DISCARD')"
      :is-loading="saving"
      @confirm="discard"
    />
  </article>
</template>
