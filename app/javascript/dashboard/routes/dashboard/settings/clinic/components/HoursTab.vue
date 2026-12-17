<script setup>
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';

defineProps({ disabled: { type: Boolean, default: false } });

const form = defineModel({ type: Object, required: true });
const { t } = useI18n();
</script>

<template>
  <div class="flex flex-col divide-y divide-n-weak">
    <div
      class="grid grid-cols-1 gap-3 pb-3 text-sm font-medium md:grid-cols-[10rem_7rem_7rem_1fr] text-n-slate-12"
    >
      <span class="md:col-span-3">
        {{ t('CLINIC_FIELD_HELP.UNIT.BUSINESS_HOURS.TITLE') }}
        <FieldHelp help-key="UNIT.BUSINESS_HOURS" />
      </span>
      <span>
        {{ t('CLINIC_FIELD_HELP.SETUP.HOURS_NOTE.TITLE') }}
        <FieldHelp help-key="SETUP.HOURS_NOTE" />
      </span>
    </div>
    <div
      v-for="hour in form.business_hours"
      :key="hour.weekday"
      class="grid items-center grid-cols-1 gap-3 py-3 md:grid-cols-[10rem_7rem_7rem_1fr]"
    >
      <label class="flex items-center gap-3 text-sm text-n-slate-12">
        <Switch v-model="hour.active" :disabled="disabled" />
        {{ t(`CLINIC_SETTINGS.WEEKDAYS.${hour.weekday}`) }}
      </label>
      <template v-if="hour.active">
        <Input
          v-model="hour.opens_at"
          type="time"
          :disabled="disabled"
          :message-type="hour.opens_at ? 'info' : 'error'"
        />
        <Input
          v-model="hour.closes_at"
          type="time"
          :disabled="disabled"
          :message-type="hour.closes_at ? 'info' : 'error'"
        />
        <Input
          v-model="hour.note"
          :placeholder="t('CLINIC_SETTINGS.HOURS.NOTE')"
          :disabled="disabled"
        />
      </template>
      <span v-else class="text-sm text-n-slate-11 md:col-span-3">
        {{ t('CLINIC_SETTINGS.HOURS.CLOSED') }}
      </span>
    </div>
  </div>
</template>
