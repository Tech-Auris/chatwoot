<script setup>
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';
import FieldHelpLabel from 'dashboard/components-next/fieldHelp/FieldHelpLabel.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import ErpItemPicker from 'dashboard/components-next/clinic/ErpItemPicker.vue';
import { useErpCatalog } from 'dashboard/composables/useErpCatalog';
import ListEditor from './ListEditor.vue';
import { LIMITS } from '../helpers';

defineProps({ disabled: { type: Boolean, default: false } });

const form = defineModel({ type: Object, required: true });
const { t } = useI18n();
const { isConnected: erpConnected } = useErpCatalog();

const FIELDS = {
  IDENTIFICATION: ['name', 'email'],
  ADDRESS: [
    'zip_code',
    'street',
    'number',
    'complement',
    'neighborhood',
    'city',
    'state',
    'maps_url',
  ],
  CONTACT: ['instagram_url', 'website_url'],
};
// Field and section help (CLINIC_FIELD_HELP).
const FIELD_HELP = { name: 'UNIT.NAME' };
const SECTION_HELP = { ADDRESS: 'UNIT.ADDRESS', CONTACT: 'UNIT.CONTACT' };

const addPhone = () => {
  form.value.phones.push({ sector: '', number: '', responsible: '' });
};
const removePhone = index => {
  form.value.phones.splice(index, 1);
};
</script>

<template>
  <div class="flex flex-col gap-6">
    <section
      v-for="(fields, section) in FIELDS"
      :key="section"
      class="flex flex-col gap-3"
    >
      <h3 class="text-sm font-semibold text-n-slate-12">
        {{ t(`CLINIC_SETTINGS.INFO.${section}`) }}
        <FieldHelp
          v-if="SECTION_HELP[section]"
          :help-key="SECTION_HELP[section]"
        />
      </h3>
      <div class="grid grid-cols-1 gap-3 md:grid-cols-2">
        <template v-for="field in fields" :key="field">
          <div v-if="FIELD_HELP[field]" class="flex flex-col min-w-0 gap-1">
            <FieldHelpLabel
              :label="t(`CLINIC_SETTINGS.FIELDS.${field.toUpperCase()}`)"
              :help-key="FIELD_HELP[field]"
              :for="`clinic-unit-${field}`"
            />
            <Input
              :id="`clinic-unit-${field}`"
              v-model="form[field]"
              :disabled="disabled"
            />
          </div>
          <Input
            v-else
            v-model="form[field]"
            :label="t(`CLINIC_SETTINGS.FIELDS.${field.toUpperCase()}`)"
            :disabled="disabled"
          />
        </template>
        <ErpItemPicker
          v-if="section === 'IDENTIFICATION' && erpConnected"
          v-model:code="form.integration_code"
          v-model:name="form.integration_name"
          category="units"
          :disabled="disabled"
        />
      </div>
      <ListEditor
        v-if="section === 'ADDRESS'"
        v-model="form.references"
        :label="t('CLINIC_SETTINGS.FIELDS.REFERENCES')"
        help-key="UNIT.REFERENCES"
        :max="LIMITS.references"
        :disabled="disabled"
      />
    </section>

    <section class="flex flex-col gap-3">
      <h3 class="text-sm font-semibold text-n-slate-12">
        {{ t('CLINIC_SETTINGS.INFO.PHONES') }}
        <FieldHelp help-key="UNIT.CONTACT" />
      </h3>
      <div
        v-for="(phone, index) in form.phones"
        :key="index"
        class="grid grid-cols-1 gap-2 md:grid-cols-[1fr_1fr_1fr_auto]"
      >
        <Input
          v-model="phone.sector"
          :placeholder="t('CLINIC_SETTINGS.FIELDS.PHONE_SECTOR')"
          :disabled="disabled"
        />
        <Input
          v-model="phone.number"
          :placeholder="t('CLINIC_SETTINGS.FIELDS.PHONE_NUMBER')"
          :disabled="disabled"
        />
        <Input
          v-model="phone.responsible"
          :placeholder="t('CLINIC_SETTINGS.FIELDS.PHONE_RESPONSIBLE')"
          :disabled="disabled"
        />
        <Button
          v-if="!disabled"
          icon="i-lucide-trash-2"
          variant="ghost"
          color="slate"
          size="sm"
          @click="removePhone(index)"
        />
      </div>
      <Button
        v-if="!disabled"
        class="self-start"
        :label="t('CLINIC_SETTINGS.LIST.ADD')"
        icon="i-lucide-plus"
        variant="link"
        size="sm"
        @click="addPhone"
      />
    </section>

    <label class="flex items-center gap-3 text-sm text-n-slate-12">
      <Switch v-model="form.telemedicine" :disabled="disabled" />
      {{ t('CLINIC_SETTINGS.FIELDS.TELEMEDICINE') }}
      <FieldHelp help-key="UNIT.TELEMEDICINE" />
    </label>
  </div>
</template>
