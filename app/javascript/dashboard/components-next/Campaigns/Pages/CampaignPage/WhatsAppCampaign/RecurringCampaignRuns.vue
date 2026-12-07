<script setup>
import { ref, computed, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import CampaignsAPI from 'dashboard/api/campaigns';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import EditRecurringCampaignDialog from './EditRecurringCampaignDialog.vue';

// A recurring campaign opened: pause, resume, end or edit it, and one row per
// date it went out (or was skipped). Each row opens that date's own report.
const props = defineProps({
  campaign: { type: Object, required: true },
});

const emit = defineEmits(['updated']);

const { t } = useI18n();
const route = useRoute();
const router = useRouter();

const runs = ref([]);
const isLoading = ref(false);
const isChanging = ref(false);
const endDialogRef = ref(null);
const editDialogRef = ref(null);

const status = computed(() => props.campaign.recurrence_status);

const fetchRuns = async () => {
  isLoading.value = true;
  try {
    const { data } = await CampaignsAPI.runs(props.campaign.id);
    runs.value = data.payload;
  } finally {
    isLoading.value = false;
  }
};

onMounted(fetchRuns);

const changeRecurrence = async action => {
  isChanging.value = true;
  try {
    const { data } = await CampaignsAPI.changeRecurrence(
      props.campaign.id,
      action
    );
    emit('updated', data);
    endDialogRef.value?.close();
  } catch {
    useAlert(t('CAMPAIGN.WHATSAPP.RECURRENCE.ERROR'));
  } finally {
    isChanging.value = false;
  }
};

const formatDate = timestamp =>
  new Date(timestamp * 1000).toLocaleString('pt-BR', {
    dateStyle: 'short',
    timeStyle: 'short',
  });

const runStatus = run => {
  if (run.skipped_reason) return t('CAMPAIGN.WHATSAPP.RECURRENCE.RUNS.SKIPPED');
  return run.status === 'completed'
    ? t('CAMPAIGN.WHATSAPP.RECURRENCE.RUNS.DONE')
    : t('CAMPAIGN.WHATSAPP.RECURRENCE.RUNS.SCHEDULED');
};

const skippedReason = reason =>
  reason === 'template_blocked'
    ? t('CAMPAIGN.WHATSAPP.RECURRENCE.RUNS.TEMPLATE_BLOCKED')
    : reason;

const openRun = run =>
  router.push({
    name: 'campaigns_whatsapp_report',
    params: { ...route.params, campaignId: run.id },
  });

const COLUMNS = [
  'DATE',
  'STATUS',
  'AUDIENCE',
  'SENT',
  'SKIPPED_RECENT',
  'OPT_OUT',
  'REPLIES',
];
</script>

<template>
  <div class="flex flex-col gap-4">
    <div v-if="status !== 'ended'" class="flex flex-wrap gap-2">
      <Button
        v-if="status === 'active'"
        variant="faded"
        color="slate"
        size="sm"
        icon="i-lucide-pause"
        :label="t('CAMPAIGN.WHATSAPP.RECURRENCE.ACTIONS.PAUSE')"
        :is-loading="isChanging"
        @click="changeRecurrence('pause')"
      />
      <Button
        v-else
        variant="faded"
        color="slate"
        size="sm"
        icon="i-lucide-play"
        :label="t('CAMPAIGN.WHATSAPP.RECURRENCE.ACTIONS.RESUME')"
        :is-loading="isChanging"
        @click="changeRecurrence('resume')"
      />
      <Button
        variant="faded"
        color="slate"
        size="sm"
        icon="i-lucide-pencil"
        :label="t('CAMPAIGN.WHATSAPP.RECURRENCE.ACTIONS.EDIT')"
        @click="editDialogRef?.open()"
      />
      <Button
        variant="faded"
        color="ruby"
        size="sm"
        icon="i-lucide-circle-stop"
        :label="t('CAMPAIGN.WHATSAPP.RECURRENCE.ACTIONS.END')"
        @click="endDialogRef?.open()"
      />
    </div>

    <h2 class="mb-0 text-base font-medium text-n-slate-12">
      {{ t('CAMPAIGN.WHATSAPP.RECURRENCE.RUNS.TITLE') }}
    </h2>
    <p v-if="isLoading" class="text-sm text-n-slate-11">
      {{ t('CAMPAIGN.WHATSAPP.REPORT.LOADING') }}
    </p>
    <p v-else-if="!runs.length" class="text-sm text-n-slate-11">
      {{ t('CAMPAIGN.WHATSAPP.RECURRENCE.RUNS.EMPTY') }}
    </p>
    <table v-else class="w-full text-sm">
      <thead>
        <tr
          class="text-left text-xs uppercase text-n-slate-11 border-b border-n-weak"
        >
          <th v-for="column in COLUMNS" :key="column" class="py-2 pr-3">
            {{ t(`CAMPAIGN.WHATSAPP.RECURRENCE.RUNS.${column}`) }}
          </th>
        </tr>
      </thead>
      <tbody>
        <tr
          v-for="run in runs"
          :key="run.id"
          class="align-top border-b cursor-pointer border-n-weak/50 hover:bg-n-alpha-1"
          @click="openRun(run)"
        >
          <td class="py-2 pr-3 text-n-slate-12">
            {{ formatDate(run.scheduled_at) }}
          </td>
          <td class="py-2 pr-3">
            <span class="text-n-slate-12">{{ runStatus(run) }}</span>
            <div v-if="run.skipped_reason" class="text-xs text-n-ruby-11">
              {{ skippedReason(run.skipped_reason) }}
            </div>
          </td>
          <td class="py-2 pr-3 tabular-nums">
            {{ run.audience_count ?? '—' }}
          </td>
          <td class="py-2 pr-3 tabular-nums">{{ run.sent_count }}</td>
          <td class="py-2 pr-3 tabular-nums">
            {{ run.skipped_recent_count }}
          </td>
          <td class="py-2 pr-3 tabular-nums">
            {{ run.skipped_opt_out_count }}
          </td>
          <td class="py-2 pr-3 tabular-nums">{{ run.replies_count }}</td>
        </tr>
      </tbody>
    </table>

    <Dialog
      ref="endDialogRef"
      type="alert"
      :title="t('CAMPAIGN.WHATSAPP.RECURRENCE.END_CONFIRM.TITLE')"
      :description="t('CAMPAIGN.WHATSAPP.RECURRENCE.END_CONFIRM.DESCRIPTION')"
      :confirm-button-label="t('CAMPAIGN.WHATSAPP.RECURRENCE.ACTIONS.END')"
      :is-loading="isChanging"
      @confirm="changeRecurrence('end')"
    />
    <EditRecurringCampaignDialog
      ref="editDialogRef"
      :campaign="campaign"
      @updated="emit('updated', $event)"
    />
  </div>
</template>
