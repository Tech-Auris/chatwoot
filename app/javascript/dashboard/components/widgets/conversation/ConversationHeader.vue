<script setup>
import { computed, ref } from 'vue';
import { useRoute } from 'vue-router';
import { useStore } from 'vuex';
import { useElementSize } from '@vueuse/core';
import BackButton from '../BackButton.vue';
import InboxName from '../InboxName.vue';
import AiStatusBadge from 'dashboard/components-next/Conversation/AiStatusBadge.vue';
import FollowUpBadge from 'dashboard/components-next/Conversation/FollowUpBadge.vue';
import FunnelStageBadge from 'dashboard/components-next/Conversation/FunnelStageBadge.vue';
import ContactPipelinesButton from 'dashboard/components-next/Conversation/ContactPipelinesButton.vue';
import { useAccount } from 'dashboard/composables/useAccount';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { isConductingFlow } from 'dashboard/components-next/Conversation/flowExecutionFormatters';
import MoreActions from './MoreActions.vue';
import ConversationCallButton from './ConversationCallButton.vue';
import Avatar from 'next/avatar/Avatar.vue';
import SLACardLabel from './components/SLACardLabel.vue';
import wootConstants from 'dashboard/constants/globals';
import { conversationListPageURL } from 'dashboard/helper/URLHelper';
import { snoozedReopenTime } from 'dashboard/helper/snoozeHelpers';
import { useInbox } from 'dashboard/composables/useInbox';
import { useI18n } from 'vue-i18n';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { useAlert } from 'dashboard/composables';

const props = defineProps({
  chat: {
    type: Object,
    default: () => ({}),
  },
  showBackButton: {
    type: Boolean,
    default: false,
  },
});

const { t } = useI18n();
const store = useStore();
const route = useRoute();
const conversationHeader = ref(null);
const { width } = useElementSize(conversationHeader);
const { isAWebWidgetInbox } = useInbox();

const currentChat = computed(() => store.getters.getSelectedChat);

// The funnel badge only exists for accounts that use the funnel at all.
// `getCurrentAccount` is not a getter — reading it yields undefined, which
// would hide the badge on every account, funnel or not.
const { currentAccount, isCloudFeatureEnabled } = useAccount();
const isFunnelEnabled = computed(
  () => currentAccount.value?.funnel_enabled === true
);

// The Secretária block is not "in flow": she drives the conversation there.
const isInFlow = computed(
  () =>
    isCloudFeatureEnabled(FEATURE_FLAGS.FLOW_BUILDER) &&
    isConductingFlow(props.chat?.flow_execution)
);

const accountId = computed(() => store.getters.getCurrentAccountId);

const chatMetadata = computed(() => props.chat.meta);

const backButtonUrl = computed(() => {
  const {
    params: { inbox_id: inboxId, label, teamId, id: customViewId },
    name,
  } = route;

  const conversationTypeMap = {
    conversation_through_mentions: 'mention',
    conversation_through_participating: 'participating',
    conversation_through_unattended: 'unattended',
  };
  return conversationListPageURL({
    accountId: accountId.value,
    inboxId,
    label,
    teamId,
    conversationType: conversationTypeMap[name],
    customViewId,
  });
});

const isHMACVerified = computed(() => {
  if (!isAWebWidgetInbox.value) {
    return true;
  }
  return chatMetadata.value.hmac_verified;
});

const currentContact = computed(() =>
  store.getters['contacts/getContact'](props.chat.meta.sender.id)
);
// The header is crowded — avatar, name, id, inbox, AI badge, SLA and actions.
// A long contact name would push the badges out of view, so it is cut here and
// kept whole in the tooltip.
const CONTACT_NAME_LIMIT = 20;

const contactDisplayName = computed(() => {
  const name = currentContact.value?.name || '';
  return name.length > CONTACT_NAME_LIMIT
    ? `${name.slice(0, CONTACT_NAME_LIMIT)}…`
    : name;
});

const isSnoozed = computed(
  () => currentChat.value.status === wootConstants.STATUS_TYPE.SNOOZED
);

const snoozedDisplayText = computed(() => {
  const { snoozed_until: snoozedUntil } = currentChat.value;
  if (snoozedUntil) {
    return `${t('CONVERSATION.HEADER.SNOOZED_UNTIL')} ${snoozedReopenTime(snoozedUntil)}`;
  }
  return t('CONVERSATION.HEADER.SNOOZED_UNTIL_NEXT_REPLY');
});

const inbox = computed(() => {
  const { inbox_id: inboxId } = props.chat;
  return store.getters['inboxes/getInbox'](inboxId);
});

const hasMultipleInboxes = computed(
  () => store.getters['inboxes/getInboxes'].length > 1
);

const hasSlaPolicyId = computed(() => props.chat?.sla_policy_id);

const summary = computed(() => props.chat?.summary?.trim() || '');

const copyConversationId = async () => {
  try {
    await copyTextToClipboard(String(props.chat.id));
    useAlert(t('CONVERSATION.HEADER.COPY_ID_SUCCESS'));
  } catch (error) {
    // error
  }
};
</script>

<template>
  <div
    ref="conversationHeader"
    class="flex flex-col gap-3 items-stretch flex-1 w-full min-w-0 xl:flex-row xl:items-center px-3 py-4 min-h-fit xl:min-h-12"
  >
    <div
      class="flex items-center justify-start w-full xl:w-auto max-w-full min-w-0 xl:flex-shrink-0"
    >
      <BackButton
        v-if="showBackButton"
        :back-url="backButtonUrl"
        class="ltr:mr-2 rtl:ml-2"
      />
      <Avatar
        :name="currentContact.name"
        :src="currentContact.thumbnail"
        :size="32"
        :status="currentContact.availability_status"
        hide-offline-status
        rounded-full
      />
      <div
        class="flex flex-col items-start gap-0.5 min-w-0 ml-2 overflow-hidden rtl:ml-0 rtl:mr-2 flex-1"
      >
        <div class="flex flex-row items-center max-w-full gap-1 p-0 m-0">
          <span
            v-tooltip="currentContact.name"
            class="text-sm font-medium truncate leading-tight text-n-slate-12"
          >
            {{ contactDisplayName }}
          </span>
          <fluent-icon
            v-if="!isHMACVerified"
            v-tooltip="$t('CONVERSATION.UNVERIFIED_SESSION')"
            size="14"
            class="text-n-amber-10 my-0 mx-0 min-w-[14px] flex-shrink-0"
            icon="warning"
          />
        </div>

        <div
          class="flex items-center gap-1 overflow-hidden text-xs conversation--header--actions text-n-slate-11 text-ellipsis whitespace-nowrap"
        >
          <button
            type="button"
            class="truncate text-label-small text-n-slate-11 hover:text-n-slate-12 !p-0 cucursor-pointer"
            @click="copyConversationId"
          >
            {{ `#${chat.id}` }}
          </button>
          <span v-if="hasMultipleInboxes">•</span>
          <InboxName v-if="hasMultipleInboxes" :inbox="inbox" class="!mx-0" />
          <span v-if="isSnoozed">•</span>
          <span v-if="isSnoozed" class="font-medium text-n-amber-10">
            {{ snoozedDisplayText }}
          </span>
        </div>
      </div>
    </div>
    <div class="flex justify-start xl:flex-1 xl:justify-center xl:px-3 min-w-0">
      <div
        v-if="summary"
        v-tooltip="{
          content: summary,
          placement: 'bottom',
          popperClass: 'tooltip-balloon',
        }"
        class="flex items-start gap-2 px-2 py-1 rounded-lg bg-n-slate-3 dark:bg-n-solid-3 max-w-2xl cursor-help"
      >
        <span
          class="i-lucide-message-square-quote size-3 mt-0.5 flex-shrink-0 text-n-blue-11"
        />
        <p class="m-0 text-[10px] leading-snug text-n-blue-11 line-clamp-2">
          {{ summary }}
        </p>
      </div>
    </div>
    <div
      class="flex flex-row flex-wrap items-center justify-start xl:justify-end gap-2 w-full xl:w-auto xl:flex-shrink header-actions-wrap"
    >
      <!-- The AI, FUP and funnel stage controls sit 12px apart; the AI badge
           is a button, so its global padding is dropped here. -->
      <AiStatusBadge
        v-if="chat?.id"
        size="md"
        class="!p-0 me-1"
        :conversation-id="chat.id"
        :ai-enabled="chat.ai_enabled !== false"
        :contact-ai-disabled="!!currentContact.ai_disabled"
        :disabled-by-flow="isInFlow"
      />
      <span
        v-if="isInFlow"
        v-tooltip="chat.flow_execution.flow_name"
        class="inline-flex items-center gap-1 px-2 py-0.5 text-xs font-medium rounded-full max-w-48 bg-n-blue-3 text-n-blue-11"
      >
        <span class="i-lucide-zap size-3 flex-shrink-0" />
        <span class="truncate">
          {{
            $t('FLOW_CONVERSATION.HEADER.IN_FLOW', {
              flowName: chat.flow_execution.flow_name,
            })
          }}
        </span>
      </span>
      <FollowUpBadge
        v-if="chat?.follow_up"
        size="md"
        :conversation-id="chat.id"
        class="me-1"
        :follow-up="chat.follow_up"
      />
      <FunnelStageBadge
        v-if="chat?.id && isFunnelEnabled"
        :conversation-id="chat.id"
        :stage="chat.funnel_stage"
      />
      <ContactPipelinesButton
        v-if="isFunnelEnabled && currentContact.id"
        :contact-id="currentContact.id"
      />
      <SLACardLabel
        v-if="hasSlaPolicyId"
        :chat="chat"
        show-extended-info
        :parent-width="width"
        class="hidden md:flex"
      />
      <ConversationCallButton :inbox="inbox" :chat="currentChat" />
      <MoreActions :conversation-id="currentChat.id" />
    </div>
  </div>
</template>
