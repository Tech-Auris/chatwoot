<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMessageFormatter } from 'shared/composables/useMessageFormatter';
import { useMapGetter } from 'dashboard/composables/store';
import { getInboxIconByType } from 'dashboard/helper/inbox';
import { buildRecurrenceDescription } from 'dashboard/helper/recurrenceHelpers';

import CardLayout from 'dashboard/components-next/CardLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import LiveChatCampaignDetails from './LiveChatCampaignDetails.vue';
import SMSCampaignDetails from './SMSCampaignDetails.vue';

const props = defineProps({
  title: {
    type: String,
    default: '',
  },
  message: {
    type: String,
    default: '',
  },
  isLiveChatType: {
    type: Boolean,
    default: false,
  },
  isEnabled: {
    type: Boolean,
    default: false,
  },
  status: {
    type: String,
    default: '',
  },
  sender: {
    type: Object,
    default: null,
  },
  inbox: {
    type: Object,
    default: null,
  },
  scheduledAt: {
    type: Number,
    default: 0,
  },
  templateParams: {
    type: Object,
    default: null,
  },
  audience: {
    type: Array,
    default: () => [],
  },
  audienceFileName: {
    type: String,
    default: '',
  },
  cadenceSeconds: {
    type: Number,
    default: 0,
  },
  conversationLabel: {
    type: String,
    default: '',
  },
  // A recurring campaign: how it repeats, whether it is active, paused or
  // ended, and when it goes out next.
  recurrenceRule: {
    type: Object,
    default: null,
  },
  recurrenceStatus: {
    type: String,
    default: '',
  },
  nextRunAt: {
    type: Number,
    default: 0,
  },
  // The report page reuses this card to show the campaign it is reporting on,
  // where editing, deleting or opening the report again make no sense.
  hideActions: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits(['edit', 'delete', 'report']);

const { t, locale } = useI18n();

const STATUS_COMPLETED = 'completed';

const { formatMessage } = useMessageFormatter();

const isRecurring = computed(() => !!props.recurrenceRule);

const isActive = computed(() => {
  if (isRecurring.value) return props.recurrenceStatus === 'active';
  return props.isLiveChatType
    ? props.isEnabled
    : props.status !== STATUS_COMPLETED;
});

const recurrenceDescription = computed(() =>
  isRecurring.value
    ? buildRecurrenceDescription(props.recurrenceRule, t, locale.value)
    : ''
);

const nextRunText = computed(() =>
  props.nextRunAt
    ? new Date(props.nextRunAt * 1000).toLocaleString(locale.value, {
        dateStyle: 'short',
        timeStyle: 'short',
      })
    : ''
);

const statusTextColor = computed(() => ({
  'text-n-teal-11': isActive.value,
  'text-n-slate-12': !isActive.value,
}));

const campaignStatus = computed(() => {
  if (isRecurring.value) {
    return t(
      `CAMPAIGN.WHATSAPP.RECURRENCE.STATUS.${props.recurrenceStatus.toUpperCase()}`
    );
  }
  if (props.isLiveChatType) {
    return props.isEnabled
      ? t('CAMPAIGN.LIVE_CHAT.CARD.STATUS.ENABLED')
      : t('CAMPAIGN.LIVE_CHAT.CARD.STATUS.DISABLED');
  }

  return props.status === STATUS_COMPLETED
    ? t('CAMPAIGN.SMS.CARD.STATUS.COMPLETED')
    : t('CAMPAIGN.SMS.CARD.STATUS.SCHEDULED');
});

const inboxName = computed(() => props.inbox?.name || '');

const inboxIcon = computed(() => {
  const { medium, channel_type: type } = props.inbox;
  return getInboxIconByType(type, medium);
});

const accountLabels = useMapGetter('labels/getLabels');

const templateName = computed(() => props.templateParams?.name || '');

const audienceLabels = computed(() => {
  const audienceLabelIds = (props.audience || [])
    .filter(item => item?.type === 'Label')
    .map(item => Number(item.id));
  if (!audienceLabelIds.length) return [];

  const idToLabel = new Map(
    accountLabels.value.map(label => [Number(label.id), label])
  );
  return audienceLabelIds.map(id => {
    const match = idToLabel.get(id);
    return {
      id,
      title: match?.title || `#${id}`,
      color: match?.color || '#94a3b8',
    };
  });
});

// A file audience keeps no labels, so the card names the file the operator
// uploaded instead of leaving the audience line empty.
const cadenceLabel = computed(() => {
  const seconds = props.cadenceSeconds;
  if (!seconds) return '';

  return seconds % 60 === 0
    ? t('CAMPAIGN.WHATSAPP.CARD.CADENCE_MINUTES', { count: seconds / 60 })
    : t('CAMPAIGN.WHATSAPP.CARD.CADENCE_SECONDS', { count: seconds });
});

const hasCampaignDetails = computed(
  () =>
    templateName.value ||
    audienceLabels.value.length ||
    props.audienceFileName ||
    cadenceLabel.value ||
    props.conversationLabel
);
</script>

<template>
  <CardLayout layout="row">
    <div class="flex flex-col items-start justify-between flex-1 min-w-0 gap-2">
      <div class="flex justify-between gap-3 w-fit">
        <span
          class="text-base font-medium capitalize text-n-slate-12 line-clamp-1"
        >
          {{ title }}
        </span>
        <span
          class="text-xs font-medium inline-flex items-center h-6 px-2 py-0.5 rounded-md bg-n-alpha-2"
          :class="statusTextColor"
        >
          {{ campaignStatus }}
        </span>
        <span
          v-if="isRecurring"
          class="text-xs font-medium inline-flex items-center gap-1 h-6 px-2 py-0.5 rounded-md bg-n-iris-3 text-n-iris-11"
        >
          <span class="i-lucide-repeat size-3" />
          {{ t('CAMPAIGN.WHATSAPP.RECURRENCE.BADGE') }}
        </span>
      </div>
      <div
        v-if="isRecurring"
        class="flex flex-wrap items-center gap-x-4 gap-y-1 text-sm text-n-slate-11"
      >
        <span>{{ recurrenceDescription }}</span>
        <span v-if="nextRunText">
          {{
            t('CAMPAIGN.WHATSAPP.RECURRENCE.NEXT_RUN', { date: nextRunText })
          }}
        </span>
      </div>
      <div
        v-dompurify-html="formatMessage(message, false, false, false)"
        class="text-sm text-n-slate-11 line-clamp-1 [&>p]:mb-0 h-6"
      />
      <div class="flex items-center w-full h-6 gap-2 overflow-hidden">
        <LiveChatCampaignDetails
          v-if="isLiveChatType"
          :sender="sender"
          :inbox-name="inboxName"
          :inbox-icon="inboxIcon"
        />
        <SMSCampaignDetails
          v-else
          :inbox-name="inboxName"
          :inbox-icon="inboxIcon"
          :scheduled-at="scheduledAt"
        />
      </div>
      <div
        v-if="hasCampaignDetails"
        class="flex flex-wrap items-center w-full gap-x-4 gap-y-1"
      >
        <div v-if="templateName" class="flex items-center gap-1.5 min-w-0">
          <span class="text-sm text-n-slate-11 whitespace-nowrap">
            {{ t('CAMPAIGN.WHATSAPP.CARD.TEMPLATE_LABEL') }}
          </span>
          <span
            class="text-sm font-medium truncate text-n-slate-12"
            :title="templateName"
          >
            {{ templateName }}
          </span>
        </div>
        <div v-if="audienceFileName" class="flex items-center gap-1.5 min-w-0">
          <span class="text-sm text-n-slate-11 whitespace-nowrap">
            {{ t('CAMPAIGN.WHATSAPP.CARD.AUDIENCE_FILE_LABEL') }}
          </span>
          <span
            class="text-sm font-medium truncate text-n-slate-12"
            :title="audienceFileName"
          >
            {{ audienceFileName }}
          </span>
        </div>
        <div
          v-if="audienceLabels.length"
          class="flex flex-wrap items-center gap-1.5 min-w-0"
        >
          <span class="text-sm text-n-slate-11 whitespace-nowrap">
            {{ t('CAMPAIGN.WHATSAPP.CARD.AUDIENCE_LABEL') }}
          </span>
          <woot-label
            v-for="label in audienceLabels"
            :key="label.id"
            :title="label.title"
            :color="label.color"
            variant="smooth"
            small
            class="!mb-0"
          />
        </div>
        <div v-if="cadenceLabel" class="flex items-center gap-1.5 min-w-0">
          <span class="text-sm text-n-slate-11 whitespace-nowrap">
            {{ t('CAMPAIGN.WHATSAPP.CARD.CADENCE_LABEL') }}
          </span>
          <span class="text-sm font-medium text-n-slate-12">
            {{ cadenceLabel }}
          </span>
        </div>
        <div v-if="conversationLabel" class="flex items-center gap-1.5 min-w-0">
          <span class="text-sm text-n-slate-11 whitespace-nowrap">
            {{ t('CAMPAIGN.WHATSAPP.CARD.CONVERSATION_LABEL') }}
          </span>
          <woot-label
            :title="conversationLabel"
            variant="smooth"
            small
            class="!mb-0"
          />
        </div>
      </div>
    </div>
    <div v-if="!hideActions" class="flex items-center justify-end w-20 gap-2">
      <Button
        v-if="isLiveChatType"
        variant="faded"
        size="sm"
        color="slate"
        icon="i-lucide-sliders-vertical"
        @click="emit('edit')"
      />
      <Button
        v-if="!isLiveChatType"
        variant="faded"
        color="slate"
        size="sm"
        icon="i-lucide-chart-column"
        :title="t('CAMPAIGN.WHATSAPP.CARD.REPORT')"
        @click="emit('report')"
      />
      <Button
        variant="faded"
        color="ruby"
        size="sm"
        icon="i-lucide-trash"
        @click="emit('delete')"
      />
    </div>
  </CardLayout>
</template>
