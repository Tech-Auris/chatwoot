<script setup>
import { reactive, computed, watch, ref, markRaw } from 'vue';
import { useI18n } from 'vue-i18n';
import { useVuelidate } from '@vuelidate/core';
import { required, requiredIf, minLength } from '@vuelidate/validators';
import { useMapGetter } from 'dashboard/composables/store';
import addDays from 'date-fns/addDays';
import DatePicker from 'vue-datepicker-next';
import { formatFullDateTime } from 'dashboard/helper/scheduleDateShortcutHelpers';
import CampaignsAPI from 'dashboard/api/campaigns';
import AudiencesAPI from 'dashboard/api/audiences';

import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import TagMultiSelectComboBox from 'dashboard/components-next/combobox/TagMultiSelectComboBox.vue';
import WhatsAppTemplateParser from 'dashboard/components-next/whatsapp/WhatsAppTemplateParser.vue';
import AudiencePreviewDialog from 'dashboard/components-next/Campaigns/Pages/CampaignPage/AudiencePreviewDialog.vue';
import TemplateQualityWarning from 'dashboard/components-next/whatsapp/TemplateQualityWarning.vue';
import {
  templateQualityKey,
  templateQualityDot,
  templateQualityBlocksCampaign,
} from 'dashboard/helper/templateQuality';
import InboxStatusBadge from 'dashboard/components-next/Inbox/InboxStatusBadge.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import CampaignRecurrenceSettings from './CampaignRecurrenceSettings.vue';
import { campaignWarnings } from 'dashboard/helper/whatsappHealth';

// "Usar em disparo" on an audience opens the form with it already picked.
const props = defineProps({
  initialAudienceId: { type: [Number, String], default: null },
});

const emit = defineEmits(['submit', 'cancel']);

const { t, locale } = useI18n();

const formState = {
  uiFlags: useMapGetter('campaigns/getUIFlags'),
  labels: useMapGetter('labels/getLabels'),
  inboxes: useMapGetter('inboxes/getWhatsAppInboxes'),
  getFilteredWhatsAppTemplates: useMapGetter(
    'inboxes/getFilteredWhatsAppTemplates'
  ),
};

const initialState = {
  title: '',
  inboxId: null,
  templateId: null,
  scheduledAt: null,
  selectedAudience: [],
  cadenceUnit: 'seconds',
  cadenceValue: 10,
  audienceSource: 'labels',
  audienceContactIds: [],
  savedAudienceId: null,
  shouldLabelConversations: false,
  conversationLabel: null,
  isRecurring: false,
  recurrenceRule: null,
  resendAfterDays: 30,
};

// Messages go out spaced by this interval instead of all at once. The floor of
// 10s mirrors the backend validation.
const CADENCE_OPTIONS = {
  seconds: [10, 15, 30],
  minutes: [1, 2, 5],
};

const state = reactive({ ...initialState });

const AUDIENCE_SAMPLE_CSV = '/downloads/campaign-audience-sample.csv';

const csvFileName = ref('');
const csvSummary = ref(null);
const csvError = ref('');

// A long file can skip many rows; listing them all would bury the form. The
// first few are enough to spot the pattern, and the rest are summarized.
const MAX_VISIBLE_INVALID_ROWS = 5;

const visibleInvalidRows = computed(() =>
  (csvSummary.value?.invalid_rows || []).slice(0, MAX_VISIBLE_INVALID_ROWS)
);

const hiddenInvalidRowCount = computed(() =>
  Math.max(
    (csvSummary.value?.invalid_rows || []).length - MAX_VISIBLE_INVALID_ROWS,
    0
  )
);
const isImportingCsv = ref(false);
const templateParserRef = ref(null);

const rules = {
  title: { required, minLength: minLength(1) },
  inboxId: { required },
  templateId: { required },
  scheduledAt: { required },
  // Only the source in use is required: labels when picking tags, imported
  // contacts when uploading a file.
  selectedAudience: {
    required: requiredIf(() => state.audienceSource === 'labels'),
  },
  audienceContactIds: {
    required: requiredIf(() => state.audienceSource === 'file'),
  },
  savedAudienceId: {
    required: requiredIf(() => state.audienceSource === 'audience'),
  },
  cadenceValue: { required },
  recurrenceRule: { required: requiredIf(() => state.isRecurring) },
};

const v$ = useVuelidate(rules, state);

const isCreating = computed(() => formState.uiFlags.value.isCreating);

// A calendar of our own instead of the browser's datetime field: Safari
// draws today's date in an empty one, so the field looked filled while
// Criar stayed disabled. This one stays empty until a date and time are picked.
const isSchedulePickerOpen = ref(false);

const scheduledAtText = computed(() =>
  state.scheduledAt ? formatFullDateTime(state.scheduledAt, locale.value) : ''
);

const disableBeforeToday = date => date < addDays(new Date(), -1);

const disablePastTimes = date => date < new Date();

const mapToOptions = (items, valueKey, labelKey) =>
  items?.map(item => ({
    value: item[valueKey],
    label: item[labelKey],
  })) ?? [];

const audienceList = computed(() =>
  mapToOptions(formState.labels.value, 'id', 'title')
);

// Campaigns go out through Meta's templates, so only official API numbers
// are offered, each with its status and quality as in the pencil.
const inboxOptions = computed(() =>
  (formState.inboxes.value || [])
    .filter(inbox => inbox.provider === 'whatsapp_cloud')
    .map(inbox => ({
      value: inbox.id,
      label: inbox.name,
      trailing: {
        component: markRaw(InboxStatusBadge),
        props: { inbox, labeled: true },
      },
    }))
);

const templateOptions = computed(() => {
  if (!state.inboxId) return [];
  const templates = formState.getFilteredWhatsAppTemplates.value(state.inboxId);
  return templates.map(template => {
    // Create a more user-friendly label from template name
    const friendlyName = template.name
      .replace(/_/g, ' ')
      .replace(/\b\w/g, l => l.toUpperCase());

    const qualityKey = templateQualityKey(template);
    const quality = t(`META_TEMPLATES.QUALITY.${qualityKey}`);
    const lead = `${friendlyName} (${template.language || 'en'}) ·`;
    return {
      value: template.id,
      label: `${lead} ${quality}`,
      dotLead: lead,
      dotClass: templateQualityDot(qualityKey),
      dotLabel: quality,
      template: template,
    };
  });
});

const selectedTemplate = computed(() => {
  if (!state.templateId) return null;
  return templateOptions.value.find(option => option.value === state.templateId)
    ?.template;
});

const getErrorMessage = (field, errorKey) => {
  const baseKey = 'CAMPAIGN.WHATSAPP.CREATE.FORM';
  return v$.value[field].$error ? t(`${baseKey}.${errorKey}.ERROR`) : '';
};

const formErrors = computed(() => ({
  title: getErrorMessage('title', 'TITLE'),
  inbox: getErrorMessage('inboxId', 'INBOX'),
  template: getErrorMessage('templateId', 'TEMPLATE'),
  scheduledAt: getErrorMessage('scheduledAt', 'SCHEDULED_AT'),
  audience: getErrorMessage('selectedAudience', 'AUDIENCE'),
}));

const hasRequiredTemplateParams = computed(() => {
  return templateParserRef.value?.v$?.$invalid === false || true;
});

const allAudienceSourceOptions = computed(() => [
  {
    value: 'labels',
    label: t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_SOURCE.LABELS'),
  },
  {
    value: 'file',
    label: t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_SOURCE.FILE'),
  },
  {
    value: 'audience',
    label: t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_SOURCE.SAVED'),
  },
]);

// A recurring campaign works its audience out again at every date, which only
// a saved audience (Marketing → Públicos) can do.
const audienceSourceOptions = computed(() =>
  allAudienceSourceOptions.value.filter(
    option => !state.isRecurring || option.value === 'audience'
  )
);

watch(
  () => state.isRecurring,
  isRecurring => {
    if (!isRecurring) return;
    state.audienceSource = 'audience';
    const date = state.scheduledAt || new Date();
    state.recurrenceRule ??= {
      frequency: 'weekly',
      interval: 1,
      week_days: [date.getDay()],
      end_type: 'never',
    };
  }
);

// Saved audiences (Marketing → Públicos), with their size now.
const savedAudiences = ref([]);
const savedAudienceOptions = computed(() =>
  savedAudiences.value.map(audience => ({
    value: audience.id,
    label: t('CAMPAIGN.WHATSAPP.CREATE.FORM.SAVED_AUDIENCE.OPTION', {
      name: audience.name,
      count: audience.contacts_count,
    }),
  }))
);
const savedAudiencePreview = ref(null);

// Contacts the campaign would reach, to compare with the number's daily limit,
// and those it leaves out because their marketing opt-out is on.
const audienceCount = ref(0);
const optedOutCount = ref(0);

const loadSavedAudiences = async () => {
  if (savedAudiences.value.length) return;
  const { data } = await AudiencesAPI.list();
  savedAudiences.value = data.payload;
};

watch(
  () => state.audienceSource,
  source => {
    if (source === 'audience') loadSavedAudiences();
  }
);

// Who the campaign reaches and who stays out, read again whenever the
// audience changes.
watch(
  () => state.savedAudienceId,
  async id => {
    savedAudiencePreview.value = null;
    optedOutCount.value = 0;
    if (!id) return;
    const { data } = await AudiencesAPI.campaignPreview(id);
    savedAudiencePreview.value = data;
    audienceCount.value = data.will_receive_count;
  }
);

if (props.initialAudienceId) {
  state.audienceSource = 'audience';
  state.savedAudienceId = Number(props.initialAudienceId);
  loadSavedAudiences();
}

const labelOptions = computed(() =>
  (formState.labels?.value ?? []).map(label => ({
    value: label.title,
    label: label.title,
  }))
);

// The file is turned into contacts before the campaign is created, so the
// operator sees what it produced and can fix the file instead of finding out
// when the campaign fires.
const onCsvSelected = async event => {
  const file = event.target.files?.[0];
  if (!file) return;

  csvFileName.value = file.name;
  csvError.value = '';
  csvSummary.value = null;
  state.audienceContactIds = [];
  isImportingCsv.value = true;

  try {
    const { data } = await CampaignsAPI.importAudience(file);
    state.audienceContactIds = data.contact_ids ?? [];
    csvSummary.value = data;
  } catch (error) {
    csvError.value =
      error?.response?.data?.error ??
      t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_FILE.ERROR');
  } finally {
    isImportingCsv.value = false;
  }
};

const audiencePreviewRef = ref(null);

// Enabled only once there is an audience to look at, which is also the moment
// the list stops being empty.
const canPreviewAudience = computed(() => {
  if (state.audienceSource === 'audience') return !!state.savedAudienceId;
  return state.audienceSource === 'file'
    ? state.audienceContactIds.length > 0
    : (state.selectedAudience?.length ?? 0) > 0;
});

const openAudiencePreview = () => audiencePreviewRef.value?.open();

const audiencePayload = () => {
  if (state.audienceSource === 'audience') {
    return [{ id: state.savedAudienceId, type: 'Audience' }];
  }
  return state.audienceSource === 'file'
    ? state.audienceContactIds.map(id => ({ id, type: 'Contact' }))
    : state.selectedAudience?.map(id => ({ id, type: 'Label' }));
};

const cadenceUnitOptions = computed(() => [
  {
    value: 'seconds',
    label: t('CAMPAIGN.WHATSAPP.CREATE.FORM.CADENCE.UNITS.SECONDS'),
  },
  {
    value: 'minutes',
    label: t('CAMPAIGN.WHATSAPP.CREATE.FORM.CADENCE.UNITS.MINUTES'),
  },
]);

const cadenceValues = computed(
  () => CADENCE_OPTIONS[state.cadenceUnit] ?? CADENCE_OPTIONS.seconds
);

const cadenceValueOptions = computed(() =>
  cadenceValues.value.map(value => ({ value, label: String(value) }))
);

const cadenceSeconds = computed(() =>
  state.cadenceUnit === 'minutes'
    ? Number(state.cadenceValue) * 60
    : Number(state.cadenceValue)
);

// Switching the unit keeps the field on a value that exists in the new list.
watch(
  () => state.cadenceUnit,
  () => {
    if (!cadenceValues.value.includes(Number(state.cadenceValue))) {
      state.cadenceValue = cadenceValues.value[0];
    }
  }
);

// A Baixa, paused or disabled template would only hurt the number when sent
// to a whole audience, so the campaign waits for another template.
const isTemplateBlocked = computed(() =>
  templateQualityBlocksCampaign(templateQualityKey(selectedTemplate.value))
);

const selectedInbox = computed(() =>
  formState.inboxes.value?.find(inbox => inbox.id === state.inboxId)
);

watch(
  () => [
    state.audienceSource,
    state.selectedAudience,
    state.audienceContactIds,
  ],
  async () => {
    // A saved audience brings its own count (see savedAudiencePreview).
    if (state.audienceSource === 'audience') return;
    const fromFile = state.audienceSource === 'file';
    const hasAudience = fromFile
      ? state.audienceContactIds.length
      : state.selectedAudience?.length;
    optedOutCount.value = 0;
    if (!hasAudience) {
      audienceCount.value = 0;
      return;
    }
    if (fromFile) audienceCount.value = state.audienceContactIds.length;
    try {
      const { data } = await CampaignsAPI.audiencePreview(
        fromFile
          ? { contactIds: state.audienceContactIds }
          : { labelIds: state.selectedAudience }
      );
      optedOutCount.value = data.meta.opted_out_count ?? 0;
      audienceCount.value =
        data.meta.total_count -
        data.meta.without_phone_count -
        optedOutCount.value;
    } catch {
      // A count the preview could not bring keeps the file's own size.
    }
  },
  { deep: true }
);

const numberWarnings = computed(() =>
  campaignWarnings(selectedInbox.value, audienceCount.value)
);

const isSubmitDisabled = computed(
  () =>
    v$.value.$invalid ||
    !hasRequiredTemplateParams.value ||
    isTemplateBlocked.value ||
    (state.audienceSource === 'audience' &&
      !!savedAudiencePreview.value?.over_limit)
);

const formatToUTCString = localDateTime =>
  localDateTime ? new Date(localDateTime).toISOString() : null;

const resetState = () => {
  Object.assign(state, initialState);
  v$.value.$reset();
};

const handleCancel = () => emit('cancel');

const prepareCampaignDetails = () => {
  // Find the selected template to get its content
  const currentTemplate = selectedTemplate.value;
  const parserData = templateParserRef.value;

  // Extract template content - this should be the template message body
  const templateContent = parserData?.renderedTemplate || '';

  // Prepare template_params object with the same structure as used in contacts
  const templateParams = {
    name: currentTemplate?.name || '',
    namespace: currentTemplate?.namespace || '',
    category: currentTemplate?.category || 'UTILITY',
    language: currentTemplate?.language || 'en_US',
    processed_params: parserData?.processedParams || {},
  };

  return {
    title: state.title,
    message: templateContent,
    template_params: templateParams,
    inbox_id: state.inboxId,
    scheduled_at: formatToUTCString(state.scheduledAt),
    cadence_seconds: cadenceSeconds.value,
    audience: audiencePayload(),
    conversation_label: state.shouldLabelConversations
      ? state.conversationLabel
      : null,
    audience_file_name:
      state.audienceSource === 'file' ? csvFileName.value : null,
    ...(state.isRecurring && {
      recurrence_rule: state.recurrenceRule,
      resend_after_days: Number(state.resendAfterDays) || 0,
    }),
  };
};

const handleSubmit = async () => {
  const isFormValid = await v$.value.$validate();
  if (!isFormValid) return;

  emit('submit', prepareCampaignDetails());
  resetState();
  handleCancel();
};

// Reset template selection when inbox changes
watch(
  () => state.inboxId,
  () => {
    state.templateId = null;
  }
);
</script>

<template>
  <form class="flex flex-col gap-4" @submit.prevent="handleSubmit">
    <Input
      v-model="state.title"
      :label="t('CAMPAIGN.WHATSAPP.CREATE.FORM.TITLE.LABEL')"
      :placeholder="t('CAMPAIGN.WHATSAPP.CREATE.FORM.TITLE.PLACEHOLDER')"
      :message="formErrors.title"
      :message-type="formErrors.title ? 'error' : 'info'"
    />

    <div class="flex flex-col gap-1">
      <label for="inbox" class="mb-0.5 text-sm font-medium text-n-slate-12">
        {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.INBOX.LABEL') }}
      </label>
      <ComboBox
        id="inbox"
        v-model="state.inboxId"
        :options="inboxOptions"
        :has-error="!!formErrors.inbox"
        :placeholder="t('CAMPAIGN.WHATSAPP.CREATE.FORM.INBOX.PLACEHOLDER')"
        :message="formErrors.inbox"
        class="[&>div>button]:bg-n-alpha-black2 [&>div>button:not(.focused)]:dark:outline-n-weak [&>div>button:not(.focused)]:hover:!outline-n-slate-6"
      />
      <InboxStatusBadge
        v-if="selectedInbox"
        :inbox="selectedInbox"
        labeled
        class="mt-1"
      />
    </div>

    <div class="flex flex-col gap-1">
      <label for="template" class="mb-0.5 text-sm font-medium text-n-slate-12">
        {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.TEMPLATE.LABEL') }}
      </label>
      <ComboBox
        id="template"
        v-model="state.templateId"
        :options="templateOptions"
        :has-error="!!formErrors.template"
        :placeholder="t('CAMPAIGN.WHATSAPP.CREATE.FORM.TEMPLATE.PLACEHOLDER')"
        :message="formErrors.template"
        class="[&>div>button]:bg-n-alpha-black2 [&>div>button:not(.focused)]:dark:outline-n-weak [&>div>button:not(.focused)]:hover:!outline-n-slate-6"
      />
      <p class="mt-1 text-xs text-n-slate-11">
        {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.TEMPLATE.INFO') }}
      </p>
    </div>

    <TemplateQualityWarning
      v-if="selectedTemplate"
      :template="selectedTemplate"
      :blocked="isTemplateBlocked"
    />

    <!-- Template Parser -->
    <WhatsAppTemplateParser
      v-if="selectedTemplate"
      ref="templateParserRef"
      :template="selectedTemplate"
    />

    <div class="flex flex-col gap-1">
      <label
        for="audience-source"
        class="mb-0.5 text-sm font-medium text-n-slate-12"
      >
        {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_SOURCE.LABEL') }}
      </label>
      <ComboBox
        id="audience-source"
        v-model="state.audienceSource"
        :options="audienceSourceOptions"
        class="[&>div>button]:bg-n-alpha-black2 [&>div>button:not(.focused)]:dark:outline-n-weak [&>div>button:not(.focused)]:hover:!outline-n-slate-6"
      />
    </div>

    <div v-if="state.audienceSource === 'labels'" class="flex flex-col gap-1">
      <label for="audience" class="mb-0.5 text-sm font-medium text-n-slate-12">
        {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE.LABEL') }}
      </label>
      <TagMultiSelectComboBox
        v-model="state.selectedAudience"
        :options="audienceList"
        :label="t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE.LABEL')"
        :placeholder="t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE.PLACEHOLDER')"
        :has-error="!!formErrors.audience"
        :message="formErrors.audience"
        class="[&>div>button]:bg-n-alpha-black2"
      />
    </div>

    <div
      v-else-if="state.audienceSource === 'audience'"
      class="flex flex-col gap-2"
    >
      <label
        for="saved-audience"
        class="mb-0.5 text-sm font-medium text-n-slate-12"
      >
        {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.SAVED_AUDIENCE.LABEL') }}
      </label>
      <ComboBox
        id="saved-audience"
        v-model="state.savedAudienceId"
        :options="savedAudienceOptions"
        :placeholder="
          t('CAMPAIGN.WHATSAPP.CREATE.FORM.SAVED_AUDIENCE.PLACEHOLDER')
        "
        class="[&>div>button]:bg-n-alpha-black2"
      />
      <div
        v-if="savedAudiencePreview"
        class="flex flex-col gap-1 px-3 py-2 text-xs rounded-lg bg-n-alpha-2 text-n-slate-11"
      >
        <p class="mb-0 text-n-slate-12">
          {{
            t('CAMPAIGN.WHATSAPP.CREATE.FORM.SAVED_AUDIENCE.FROZEN_NOTE', {
              count: savedAudiencePreview.total_count,
            })
          }}
        </p>
        <p class="mb-0">
          {{
            t('CAMPAIGN.WHATSAPP.CREATE.FORM.SAVED_AUDIENCE.WILL_RECEIVE', {
              count: savedAudiencePreview.will_receive_count,
            })
          }}
        </p>
        <p v-if="savedAudiencePreview.opted_out_count" class="mb-0">
          {{
            t('CAMPAIGN.WHATSAPP.CREATE.FORM.SAVED_AUDIENCE.OPTED_OUT', {
              count: savedAudiencePreview.opted_out_count,
            })
          }}
        </p>
        <p v-if="savedAudiencePreview.without_phone_count" class="mb-0">
          {{
            t('CAMPAIGN.WHATSAPP.CREATE.FORM.SAVED_AUDIENCE.WITHOUT_PHONE', {
              count: savedAudiencePreview.without_phone_count,
            })
          }}
        </p>
        <p v-if="savedAudiencePreview.already_received_count" class="mb-0">
          {{
            t('CAMPAIGN.WHATSAPP.CREATE.FORM.SAVED_AUDIENCE.ALREADY_RECEIVED', {
              count: savedAudiencePreview.already_received_count,
            })
          }}
        </p>
        <p v-if="savedAudiencePreview.over_limit" class="mb-0 text-n-ruby-11">
          {{
            t('CAMPAIGN.WHATSAPP.CREATE.FORM.SAVED_AUDIENCE.OVER_LIMIT', {
              limit: savedAudiencePreview.limit,
            })
          }}
        </p>
      </div>
    </div>

    <div v-else class="flex flex-col gap-1">
      <label
        for="audience-file"
        class="mb-0.5 text-sm font-medium text-n-slate-12"
      >
        {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_FILE.LABEL') }}
      </label>
      <p class="mb-1 text-xs text-n-slate-11">
        {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_FILE.INFO') }}
        <a
          :href="AUDIENCE_SAMPLE_CSV"
          download="campaign-audience-sample.csv"
          class="text-n-blue-text"
        >
          {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_FILE.SAMPLE') }}
        </a>
      </p>
      <input
        id="audience-file"
        type="file"
        accept=".csv,text/csv"
        class="text-sm text-n-slate-12 file:mr-3 file:rounded-lg file:border-0 file:bg-n-alpha-2 file:px-3 file:py-1.5 file:text-sm file:text-n-slate-12"
        @change="onCsvSelected"
      />
      <p v-if="isImportingCsv" class="mt-1 text-xs text-n-slate-11">
        {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_FILE.IMPORTING') }}
      </p>
      <p v-else-if="csvError" class="mt-1 text-xs text-n-ruby-11">
        {{ csvError }}
      </p>
      <p v-else-if="csvSummary" class="mt-1 text-xs text-n-slate-11">
        {{
          t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_FILE.SUMMARY', {
            total: state.audienceContactIds.length,
            created: csvSummary.created_count,
            reused: csvSummary.reused_count,
          })
        }}
        <span v-if="csvSummary.invalid_rows?.length" class="text-n-ruby-11">
          {{
            t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_FILE.INVALID', {
              count: csvSummary.invalid_rows.length,
            })
          }}
        </span>
      </p>
      <!-- The backend already says why each row was skipped; without this the
           operator only sees a count and has no way to fix the file. -->
      <ul
        v-if="csvSummary?.invalid_rows?.length"
        class="mt-1 flex flex-col gap-0.5 text-xs text-n-ruby-11"
      >
        <li v-for="row in visibleInvalidRows" :key="row.line">
          {{
            t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_FILE.INVALID_ROW', {
              line: row.line,
              reason: row.reason,
            })
          }}
        </li>
        <li v-if="hiddenInvalidRowCount">
          {{
            t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_FILE.INVALID_MORE', {
              count: hiddenInvalidRowCount,
            })
          }}
        </li>
      </ul>
    </div>

    <div class="flex flex-col gap-1">
      <Button
        type="button"
        variant="faded"
        color="slate"
        size="sm"
        class="self-start"
        :disabled="!canPreviewAudience"
        :label="t('CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE_PREVIEW.BUTTON')"
        @click="openAudiencePreview"
      />
      <AudiencePreviewDialog
        ref="audiencePreviewRef"
        :label-ids="
          state.audienceSource === 'labels' ? state.selectedAudience : []
        "
        :contact-ids="
          state.audienceSource === 'file' ? state.audienceContactIds : []
        "
        :audience-id="
          state.audienceSource === 'audience' ? state.savedAudienceId : null
        "
      />
    </div>

    <div class="flex flex-col gap-1">
      <label
        class="flex items-center gap-2 text-sm font-medium text-n-slate-12"
      >
        <input v-model="state.shouldLabelConversations" type="checkbox" />
        {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.CONVERSATION_LABEL.TOGGLE') }}
      </label>
      <ComboBox
        v-if="state.shouldLabelConversations"
        id="conversation-label"
        v-model="state.conversationLabel"
        :options="labelOptions"
        :placeholder="
          t('CAMPAIGN.WHATSAPP.CREATE.FORM.CONVERSATION_LABEL.PLACEHOLDER')
        "
        class="mt-1 [&>div>button]:bg-n-alpha-black2 [&>div>button:not(.focused)]:dark:outline-n-weak [&>div>button:not(.focused)]:hover:!outline-n-slate-6"
      />
    </div>

    <div class="flex flex-col gap-1">
      <label for="cadence" class="mb-0.5 text-sm font-medium text-n-slate-12">
        {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.CADENCE.LABEL') }}
      </label>
      <div class="flex gap-2">
        <ComboBox
          id="cadence-unit"
          v-model="state.cadenceUnit"
          :options="cadenceUnitOptions"
          class="w-1/2 [&>div>button]:bg-n-alpha-black2 [&>div>button:not(.focused)]:dark:outline-n-weak [&>div>button:not(.focused)]:hover:!outline-n-slate-6"
        />
        <ComboBox
          id="cadence-value"
          v-model="state.cadenceValue"
          :options="cadenceValueOptions"
          class="w-1/2 [&>div>button]:bg-n-alpha-black2 [&>div>button:not(.focused)]:dark:outline-n-weak [&>div>button:not(.focused)]:hover:!outline-n-slate-6"
        />
      </div>
      <p class="mt-1 text-xs text-n-slate-11">
        {{ t('CAMPAIGN.WHATSAPP.CREATE.FORM.CADENCE.INFO') }}
      </p>
    </div>

    <!-- Label and error sit outside the picker, which centers its calendar
         icon on everything inside it. -->
    <div class="flex flex-col gap-1">
      <span class="mb-0.5 text-heading-3 text-n-slate-12">
        {{
          state.isRecurring
            ? t('CAMPAIGN.WHATSAPP.RECURRENCE.FIRST_SEND')
            : t('CAMPAIGN.WHATSAPP.CREATE.FORM.SCHEDULED_AT.LABEL')
        }}
      </span>
      <DatePicker
        v-model:value="state.scheduledAt"
        v-model:open="isSchedulePickerOpen"
        type="datetime"
        confirm
        :clearable="false"
        :editable="false"
        :show-second="false"
        :disabled-date="disableBeforeToday"
        :disabled-time="disablePastTimes"
        :confirm-text="t('CAMPAIGN.WHATSAPP.CREATE.FORM.SCHEDULED_AT.CONFIRM')"
        append-to-body
        class="!w-full"
      >
        <template #input>
          <Input
            :model-value="scheduledAtText"
            :placeholder="
              t('CAMPAIGN.WHATSAPP.CREATE.FORM.SCHEDULED_AT.PLACEHOLDER')
            "
            :message-type="formErrors.scheduledAt ? 'error' : 'info'"
            readonly
            class="cursor-pointer"
            @click="isSchedulePickerOpen = true"
          />
        </template>
      </DatePicker>
      <p
        v-if="formErrors.scheduledAt"
        class="mt-1 mb-0 text-label-small text-n-ruby-9"
      >
        {{ formErrors.scheduledAt }}
      </p>
    </div>

    <div class="flex flex-col gap-2">
      <label
        class="flex items-center gap-2 text-sm font-medium text-n-slate-12"
      >
        <Switch v-model="state.isRecurring" />
        {{ t('CAMPAIGN.WHATSAPP.RECURRENCE.TOGGLE') }}
      </label>
      <CampaignRecurrenceSettings
        v-if="state.isRecurring"
        v-model:rule="state.recurrenceRule"
        v-model:resend-after-days="state.resendAfterDays"
        :first-send="state.scheduledAt"
      />
    </div>

    <p
      v-if="optedOutCount"
      class="mb-0 px-3 py-2 rounded-lg bg-n-amber-3 text-xs text-n-amber-11"
    >
      {{
        t('CAMPAIGN.WHATSAPP.CREATE.FORM.OPTED_OUT_WARNING', optedOutCount, {
          count: optedOutCount,
        })
      }}
    </p>

    <ul
      v-if="numberWarnings.length"
      class="flex flex-col gap-1 mb-0 px-3 py-2 rounded-lg bg-n-amber-3 text-xs text-n-amber-11"
    >
      <li v-for="warning in numberWarnings" :key="warning.key">
        {{
          t(
            `CAMPAIGN.WHATSAPP.CREATE.FORM.NUMBER_STATUS.${warning.key}`,
            warning.params || {}
          )
        }}
        <span v-for="detail in warning.details" :key="detail" class="block">
          {{ detail }}
        </span>
      </li>
    </ul>

    <div class="flex gap-3 justify-between items-center w-full">
      <Button
        variant="faded"
        color="slate"
        type="button"
        :label="t('CAMPAIGN.WHATSAPP.CREATE.FORM.BUTTONS.CANCEL')"
        class="w-full bg-n-alpha-2 text-n-blue-11 hover:bg-n-alpha-3"
        @click="handleCancel"
      />
      <Button
        :label="t('CAMPAIGN.WHATSAPP.CREATE.FORM.BUTTONS.CREATE')"
        class="w-full"
        type="submit"
        :is-loading="isCreating"
        :disabled="isCreating || isSubmitDisabled"
      />
    </div>
  </form>
</template>
