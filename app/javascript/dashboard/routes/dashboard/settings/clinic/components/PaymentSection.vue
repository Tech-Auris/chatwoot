<script setup>
import { onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import ClinicUnitRecordsAPI from 'dashboard/api/clinicUnitRecords';
import Button from 'dashboard/components-next/button/Button.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import { PAYMENT_METHODS } from '../helpers';

// Private patients: one row per payment method, on or off, with the note the AI reads.
const props = defineProps({
  unitId: { type: Number, required: true },
  disabled: { type: Boolean, default: false },
});

const { t } = useI18n();
const rows = ref([]);
const isSaving = ref(false);

const load = async () => {
  const { data } = await ClinicUnitRecordsAPI.list(
    props.unitId,
    'private_payment_methods'
  );
  rows.value = PAYMENT_METHODS.map(method => {
    const saved = data.payload.find(item => item.payment_method === method);
    return saved
      ? { ...saved }
      : {
          payment_method: method,
          notes: '',
          integration_code: '',
          active: false,
        };
  });
};

const save = async () => {
  isSaving.value = true;
  try {
    await Promise.all(
      rows.value
        .filter(row => row.id || row.active)
        .map(row =>
          ClinicUnitRecordsAPI.save(
            props.unitId,
            'private_payment_methods',
            row
          )
        )
    );
    await load();
    useAlert(t('CLINIC_SETTINGS.SAVED'));
  } catch (error) {
    useAlert(t('CLINIC_SETTINGS.SAVE_ERROR'));
  } finally {
    isSaving.value = false;
  }
};

onMounted(load);
</script>

<template>
  <section class="flex flex-col gap-3">
    <div class="flex items-center justify-between">
      <h3 class="text-sm font-semibold text-n-slate-12">
        {{ t('CLINIC_SETTINGS.INSURANCE.PAYMENT_METHODS') }}
        <FieldHelp help-key="UNIT.PAYMENT_METHODS" />
      </h3>
      <Button
        v-if="!disabled"
        :label="t('CLINIC_SETTINGS.SAVE')"
        :is-loading="isSaving"
        size="sm"
        variant="outline"
        @click="save"
      />
    </div>
    <div
      v-for="row in rows"
      :key="row.payment_method"
      class="grid items-center grid-cols-1 gap-2 md:grid-cols-[14rem_1fr_10rem]"
    >
      <label class="flex items-center gap-3 text-sm text-n-slate-12">
        <Switch v-model="row.active" :disabled="disabled" />
        {{
          t(
            `CLINIC_SETTINGS.PAYMENT_METHODS.${row.payment_method.toUpperCase()}`
          )
        }}
      </label>
      <Input
        v-model="row.notes"
        :placeholder="t('CLINIC_SETTINGS.INSURANCE.PAYMENT_NOTES')"
        :disabled="disabled || !row.active"
      />
      <Input
        v-model="row.integration_code"
        :placeholder="t('CLINIC_SETTINGS.INSURANCE.INTEGRATION_CODE')"
        :disabled="disabled || !row.active"
      />
    </div>
  </section>
</template>
