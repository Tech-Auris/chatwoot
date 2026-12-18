<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import ClinicalFormTemplatesAPI from 'dashboard/api/clinicalFormTemplates';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import UpgradeInviteDialog from 'dashboard/components-next/prontuario/UpgradeInviteDialog.vue';
import {
  FIELD_TYPES,
  KINDS,
  TEXT_VARIABLES,
  isFormKind,
  toTemplateForm,
  toTemplatePayload,
} from 'shared/helpers/clinicalRecordHelper';

// Modelos do prontuário (account-wide, Padrão plan): anamnesis and evolution
// are forms built here (text, multiple choice, 0-10 scale, date); certificate,
// exam request and report are a text with variables. Never deleted, only
// deactivated. On the Free plan: a padlock with the upgrade invite.
defineProps({
  disabled: { type: Boolean, default: false },
});

const { t } = useI18n();
const { isFree } = useErpPlan();

const templates = ref([]);
const editing = ref(null);
const form = ref(null);
const saving = ref(false);
const upgradeInvite = ref(null);

const kindOptions = computed(() =>
  KINDS.map(kind => ({
    value: kind,
    label: t(`CLINICAL_RECORD.KINDS.${kind}`),
  }))
);
const typeOptions = computed(() =>
  FIELD_TYPES.map(type => ({
    value: type,
    label: t(`CLINICAL_RECORD.TEMPLATES.FIELD_TYPES.${type}`),
  }))
);

const load = async () => {
  const { data } = await ClinicalFormTemplatesAPI.get();
  templates.value = data.payload;
};

onMounted(() => {
  if (!isFree.value) load();
});

const edit = template => {
  editing.value = template;
  form.value = toTemplateForm(template);
  if (isFormKind(form.value.kind) && !form.value.fields.length) {
    form.value.fields.push({ label: '', type: 'text', options: '' });
  }
};

const cancel = () => {
  editing.value = null;
  form.value = null;
};

const addField = () => {
  form.value.fields.push({ label: '', type: 'text', options: '' });
};
const removeField = index => {
  form.value.fields.splice(index, 1);
};

const save = async () => {
  saving.value = true;
  try {
    const payload = toTemplatePayload(form.value);
    if (editing.value.id) {
      await ClinicalFormTemplatesAPI.update(editing.value.id, payload);
    } else {
      await ClinicalFormTemplatesAPI.create(payload);
    }
    useAlert(t('CLINICAL_RECORD.TEMPLATES.SAVED'));
    cancel();
    await load();
  } catch (error) {
    useAlert(
      error.response?.data?.message || t('CLINICAL_RECORD.TEMPLATES.ERROR')
    );
  } finally {
    saving.value = false;
  }
};
</script>

<template>
  <div class="flex flex-col gap-4">
    <p class="m-0 text-sm text-n-slate-11">
      {{ t('CLINICAL_RECORD.TEMPLATES.DESCRIPTION') }}
    </p>

    <div v-if="isFree" class="flex flex-wrap items-center gap-3">
      <span class="text-sm text-n-slate-11">
        {{ t('CLINICAL_RECORD.TEMPLATES.LOCKED') }}
      </span>
      <Button
        :label="t('CLINICAL_RECORD.TEMPLATES.UNLOCK')"
        icon="i-lucide-lock"
        size="sm"
        @click="upgradeInvite.open('medical_record')"
      />
    </div>

    <div v-else-if="form" class="flex flex-col gap-4">
      <div class="flex flex-wrap items-end gap-3">
        <Input
          v-model="form.name"
          class="flex-grow"
          :label="t('CLINICAL_RECORD.TEMPLATES.NAME')"
        />
        <div class="flex flex-col gap-1">
          <span class="text-sm font-medium text-n-slate-12">
            {{ t('CLINICAL_RECORD.TEMPLATES.KIND') }}
          </span>
          <Select
            v-model="form.kind"
            :options="kindOptions"
            :disabled="!!editing.id"
          />
        </div>
        <div class="flex items-center gap-2 h-10">
          <Switch v-model="form.active" />
          <span class="text-sm text-n-slate-12">
            {{ t('CLINICAL_RECORD.TEMPLATES.ACTIVE') }}
          </span>
        </div>
      </div>

      <section v-if="isFormKind(form.kind)" class="flex flex-col gap-3">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('CLINICAL_RECORD.TEMPLATES.FIELDS') }}
        </span>
        <div
          v-for="(field, index) in form.fields"
          :key="index"
          class="flex flex-col gap-2 p-3 rounded-lg outline outline-1 outline-n-weak"
        >
          <div class="flex flex-wrap items-end gap-2">
            <Input
              v-model="field.label"
              class="flex-grow"
              :label="t('CLINICAL_RECORD.TEMPLATES.FIELD_LABEL')"
            />
            <div class="flex flex-col gap-1">
              <span class="text-sm font-medium text-n-slate-12">
                {{ t('CLINICAL_RECORD.TEMPLATES.FIELD_TYPE') }}
              </span>
              <Select v-model="field.type" :options="typeOptions" />
            </div>
            <Button
              :label="t('CLINICAL_RECORD.TEMPLATES.REMOVE_FIELD')"
              variant="ghost"
              color="ruby"
              size="sm"
              @click="removeField(index)"
            />
          </div>
          <TextArea
            v-if="field.type === 'choice'"
            v-model="field.options"
            :label="t('CLINICAL_RECORD.TEMPLATES.OPTIONS')"
            :max-length="2000"
            auto-height
          />
        </div>
        <Button
          class="self-start"
          :label="t('CLINICAL_RECORD.TEMPLATES.ADD_FIELD')"
          icon="i-lucide-plus"
          variant="link"
          size="sm"
          @click="addField"
        />
      </section>
      <section v-else class="flex flex-col gap-2">
        <TextArea
          v-model="form.body"
          :label="t('CLINICAL_RECORD.TEMPLATES.BODY')"
          :max-length="20000"
          min-height="10rem"
          max-height="30rem"
          auto-height
        />
        <span class="text-xs text-n-slate-11">
          {{ t('CLINICAL_RECORD.TEMPLATES.VARIABLES') }}
          <code
            v-for="variable in TEXT_VARIABLES"
            :key="variable"
            class="ltr:ml-1 rtl:mr-1"
          >
            {{ variable }}
          </code>
        </span>
      </section>

      <div class="flex justify-end gap-2">
        <Button
          :label="t('CLINICAL_RECORD.TEMPLATES.CANCEL')"
          variant="ghost"
          color="slate"
          size="sm"
          @click="cancel"
        />
        <Button
          :label="t('CLINICAL_RECORD.TEMPLATES.SAVE')"
          size="sm"
          :is-loading="saving"
          :disabled="!form.name.trim()"
          @click="save"
        />
      </div>
    </div>

    <template v-else>
      <Button
        v-if="!disabled"
        class="self-start"
        :label="t('CLINICAL_RECORD.TEMPLATES.NEW')"
        icon="i-lucide-plus"
        size="sm"
        @click="edit({})"
      />
      <p v-if="!templates.length" class="m-0 text-sm text-n-slate-11">
        {{ t('CLINICAL_RECORD.TEMPLATES.EMPTY') }}
      </p>
      <div
        v-for="template in templates"
        :key="template.id"
        class="flex flex-wrap items-center justify-between gap-2 px-3 py-2 rounded-lg outline outline-1 outline-n-weak"
      >
        <div class="flex flex-col">
          <span class="text-sm text-n-slate-12">{{ template.name }}</span>
          <span class="text-xs text-n-slate-11">
            {{ t(`CLINICAL_RECORD.KINDS.${template.kind}`) }}
            ·
            {{
              template.active
                ? t('CLINICAL_RECORD.TEMPLATES.ACTIVE')
                : t('CLINICAL_RECORD.TEMPLATES.INACTIVE')
            }}
          </span>
        </div>
        <Button
          v-if="!disabled"
          :label="t('CLINICAL_RECORD.TEMPLATES.EDIT')"
          variant="outline"
          size="sm"
          @click="edit(template)"
        />
      </div>
    </template>
    <UpgradeInviteDialog ref="upgradeInvite" />
  </div>
</template>
