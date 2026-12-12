<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import format from 'date-fns/format';

import Input from 'dashboard/components-next/input/Input.vue';
import RecurrenceDropdown from 'dashboard/routes/dashboard/conversation/scheduledMessages/RecurrenceDropdown.vue';
import RecurrenceCustomModal from 'dashboard/routes/dashboard/conversation/scheduledMessages/RecurrenceCustomModal.vue';
import {
  buildRecurrenceDescription,
  upcomingOccurrences,
} from 'dashboard/helper/recurrenceHelpers';

// How a recurring campaign repeats: the frequency and end (the same controls
// as a recurring scheduled message), how long before a contact can get it
// again, and a summary with the next dates.
const props = defineProps({
  firstSend: { type: Date, default: null },
});

const rule = defineModel('rule', { type: Object, default: null });
const resendAfterDays = defineModel('resendAfterDays', {
  type: Number,
  default: 30,
});

const { t, locale } = useI18n();

const showCustom = ref(false);

const summary = computed(() => {
  if (!rule.value || !props.firstSend) return '';
  const dates = upcomingOccurrences(rule.value, props.firstSend)
    .map(date => format(date, 'dd/MM'))
    .join(', ');
  return t('CAMPAIGN.WHATSAPP.RECURRENCE.SUMMARY', {
    rule: buildRecurrenceDescription(rule.value, t, locale.value),
    time: format(props.firstSend, 'HH:mm'),
    dates,
  });
});
</script>

<template>
  <div class="flex flex-col gap-3 p-3 rounded-lg bg-n-alpha-2">
    <div class="flex flex-col gap-1">
      <span class="text-sm font-medium text-n-slate-12">
        {{ t('CAMPAIGN.WHATSAPP.RECURRENCE.FREQUENCY') }}
      </span>
      <RecurrenceDropdown
        v-model="rule"
        :scheduled-date="firstSend"
        hide-no-repeat
        @open-custom="showCustom = true"
      />
      <RecurrenceCustomModal
        :show="showCustom"
        :model-value="rule"
        :scheduled-date="firstSend"
        @update:model-value="rule = $event"
        @close="showCustom = false"
      />
      <p class="mb-0 text-xs text-n-slate-11">
        {{ t('CAMPAIGN.WHATSAPP.RECURRENCE.END_HINT') }}
      </p>
    </div>
    <Input
      v-model.number="resendAfterDays"
      type="number"
      min="0"
      :label="t('CAMPAIGN.WHATSAPP.RECURRENCE.RESEND_AFTER_DAYS.LABEL')"
      :message="t('CAMPAIGN.WHATSAPP.RECURRENCE.RESEND_AFTER_DAYS.HELP')"
    />
    <p v-if="summary" class="mb-0 text-xs text-n-slate-12">
      {{ summary }}
    </p>
  </div>
</template>
