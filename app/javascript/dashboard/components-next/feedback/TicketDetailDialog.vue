<script setup>
import { computed, ref } from 'vue';
import { useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';

import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { clickupTaskUrl } from './clickupTaskUrl';
import { ticketStatusBadgeClass, ticketStatusLabel } from './ticketStatus';
import { useTicketApproval } from './useTicketApproval';

// Ticket detail modal used by Meus Tickets. Shows the readonly ticket
// captured at open time (id, status, agent, problem, expected behavior,
// resposta from ops) plus a compact "Incluir mais contexto" section
// that posts a comment on the ClickUp task via AddCommentJob. While a
// ticket waits for the manager approval, an approver edits its texts and
// approves or rejects it here.

const { t } = useI18n();
const store = useStore();
const router = useRouter();

const accountId = useMapGetter('getCurrentAccountId');
const currentRole = useMapGetter('getCurrentRole');
const uiFlags = useMapGetter('tickets/getUIFlags');
const { approvalRequired, canApprove } = useTicketApproval();

const ticket = ref(null);
const dialogRef = ref(null);
const comment = ref('');
const draftProblem = ref('');
const draftExpected = ref('');
const rejectionReason = ref('');
const EMPTY_CELL = '—';

// Prefix the ticket id on the dialog title so the operator can mention
// it back to the ops team over chat / phone without having to hunt for
// it in the row.
const dialogTitle = computed(() => {
  const base = t('MEUS_TICKETS.DETAIL.TITLE');
  return ticket.value?.display_id
    ? `#${ticket.value.display_id} — ${base}`
    : base;
});

const isPendingApproval = computed(
  () => ticket.value?.approval_status === 'pending'
);
const isRejected = computed(() => ticket.value?.approval_status === 'rejected');
// The approver reviews the ticket: texts become editable, with the
// Recusar / Salvar edição / Aprovar buttons.
const isReviewing = computed(() => isPendingApproval.value && canApprove.value);
// "Sending to our team" only makes sense for a ticket that may be sent.
const isSyncPending = computed(
  () =>
    ticket.value?.sync_status === 'pending_sync' &&
    !isPendingApproval.value &&
    !isRejected.value
);
const isSyncFailed = computed(
  () => ticket.value?.sync_status === 'sync_failed'
);
// Only administrators see the ClickUp shortcut — it exposes ops-side
// internals (task id, workspace URL) that don't belong in front of the
// operator or the manager.
const isAdministrator = computed(() => currentRole.value === 'administrator');
const clickupUrl = computed(() => clickupTaskUrl(ticket.value));

// `window` is not exposed to Vue templates, so the open lives here.
const openInClickup = () => window.open(clickupUrl.value, '_blank');
const isFinished = computed(
  () => (ticket.value?.clickup_status_name || '').toLowerCase() === 'encerrado'
);

// Agent → their own tickets (backend policy enforces this).
// Manager, Administrator → any ticket in the account.
// The `sync_synced` guard is on top: without a ClickUp task id the
// comment has nowhere to land, so the affordance stays hidden.
// Also hidden on encerrado tickets — the conversation is closed from the
// ops side and re-opening it via comment would confuse the workflow.
const canComment = computed(() => {
  const role = currentRole.value;
  const roleAllowed = ['agent', 'manager', 'administrator'].includes(role);
  return (
    roleAllowed &&
    (!approvalRequired.value || canApprove.value) &&
    ticket.value?.sync_status === 'synced' &&
    !!ticket.value?.clickup_task_id &&
    !isFinished.value
  );
});

// The Atualização timeline: each row is a chronological entry contributed
// either by ops (via ClickUp's "Resposta para o Cliente") or the
// operator / manager (via the "Adicionar mais informação" comment box).
// Payload comes from the backend already chronologically sorted; the
// fallback `[]` covers pre-timeline cached tickets.
const updates = computed(() => ticket.value?.updates || []);

const timestampFormatter = new Intl.DateTimeFormat(undefined, {
  day: '2-digit',
  month: '2-digit',
  year: 'numeric',
  hour: '2-digit',
  minute: '2-digit',
});

const formatUpdateTimestamp = value => {
  if (!value) return EMPTY_CELL;
  const date = new Date(value);
  return Number.isNaN(date.getTime())
    ? EMPTY_CELL
    : timestampFormatter.format(date);
};

// "Aprovado por Carla em 09/12/2026 10:12" / "Recusado por Carla em …".
const decisionText = computed(() => {
  const status = ticket.value?.approval_status;
  if (!['approved', 'rejected'].includes(status)) return '';
  const params = {
    name: ticket.value.approved_by?.name || EMPTY_CELL,
    date: formatUpdateTimestamp(ticket.value.approval_decided_at),
  };
  return status === 'approved'
    ? t('MEUS_TICKETS.APPROVAL.APPROVED_BY', params)
    : t('MEUS_TICKETS.APPROVAL.REJECTED_BY', params);
});

const hasOriginalText = computed(
  () => !!(ticket.value?.original_problem || ticket.value?.original_expected)
);

const resetDrafts = () => {
  comment.value = '';
  draftProblem.value = ticket.value?.relatar_problema || '';
  draftExpected.value = ticket.value?.comportamento_esperado || '';
  rejectionReason.value = '';
};

const openWith = fresh => {
  ticket.value = fresh;
  resetDrafts();
  dialogRef.value?.open();
};

const handleClose = () => {
  ticket.value = null;
  resetDrafts();
};

const textsPayload = () => ({
  relatarProblema: draftProblem.value.trim(),
  comportamentoEsperado: draftExpected.value.trim(),
});

const canSaveTexts = computed(
  () => !!draftProblem.value.trim() && !!draftExpected.value.trim()
);

const decide = async (action, payload, successMessage) => {
  try {
    const updated = await store.dispatch('tickets/decide', {
      id: ticket.value.id,
      action,
      payload,
    });
    useAlert(successMessage);
    if (action === 'update') {
      ticket.value = updated;
      resetDrafts();
    } else {
      dialogRef.value?.close();
    }
  } catch (error) {
    useAlert(error?.message || t('MEUS_TICKETS.APPROVAL.ERROR'));
  }
};

const saveTexts = () =>
  decide('update', textsPayload(), t('MEUS_TICKETS.APPROVAL.SAVED'));
const approveTicket = () =>
  decide('approve', textsPayload(), t('MEUS_TICKETS.APPROVAL.APPROVED'));
const rejectTicket = () =>
  decide(
    'reject',
    { reason: rejectionReason.value.trim() },
    t('MEUS_TICKETS.APPROVAL.REJECTED')
  );

const goToMessage = () => {
  if (!ticket.value?.conversation_display_id || !ticket.value?.message_id) {
    return;
  }
  router.push({
    name: 'inbox_conversation',
    params: {
      accountId: accountId.value,
      conversation_id: ticket.value.conversation_display_id,
    },
    query: { messageId: String(ticket.value.message_id) },
  });
  dialogRef.value?.close();
};

const submitComment = async () => {
  if (!comment.value.trim() || !ticket.value?.id) return;
  try {
    await store.dispatch('tickets/addComment', {
      id: ticket.value.id,
      comment: comment.value.trim(),
    });
    useAlert(t('MEUS_TICKETS.DETAIL.COMMENT_SUCCESS'));
    comment.value = '';
    dialogRef.value?.close();
  } catch (error) {
    useAlert(error?.message || t('MEUS_TICKETS.DETAIL.COMMENT_ERROR'));
  }
};

defineExpose({ openWith });
</script>

<template>
  <Dialog
    ref="dialogRef"
    type="edit"
    width="xl"
    :title="dialogTitle"
    :description="t('MEUS_TICKETS.DETAIL.SUBTITLE')"
    :show-cancel-button="false"
    :show-confirm-button="false"
    @close="handleClose"
  >
    <div v-if="ticket" class="flex flex-col gap-5">
      <!-- Header grid: Status, Agente. ID lives in the dialog title so we
           don't duplicate it here. -->
      <div class="grid grid-cols-2 gap-4 text-sm">
        <div>
          <p class="text-xs uppercase text-n-slate-11 mb-1">
            {{ t('MEUS_TICKETS.DETAIL.STATUS') }}
          </p>
          <span
            class="inline-flex items-center px-2 py-0.5 rounded-full text-xs font-medium whitespace-nowrap"
            :class="ticketStatusBadgeClass(ticket)"
          >
            {{ ticketStatusLabel(ticket, t) }}
          </span>
        </div>
        <div>
          <p class="text-xs uppercase text-n-slate-11 mb-1">
            {{ t('MEUS_TICKETS.DETAIL.AGENT') }}
          </p>
          <p class="text-n-slate-12">
            {{ ticket.user?.name || EMPTY_CELL }}
          </p>
        </div>
      </div>

      <div
        v-if="decisionText"
        class="text-sm rounded-lg border p-3"
        :class="
          isRejected
            ? 'text-n-ruby-11 bg-n-ruby-2 border-n-ruby-6'
            : 'text-n-teal-11 bg-n-teal-2 border-n-teal-6'
        "
      >
        <p class="font-medium">{{ decisionText }}</p>
        <p
          v-if="isRejected && ticket.rejection_reason"
          class="mt-1 text-n-slate-12 whitespace-pre-wrap"
        >
          {{ ticket.rejection_reason }}
        </p>
      </div>

      <div
        v-if="isPendingApproval && !canApprove"
        class="text-xs text-n-amber-11 bg-n-amber-2 border border-n-amber-6 rounded-lg p-3"
      >
        {{ t('MEUS_TICKETS.APPROVAL.WAITING') }}
      </div>

      <template v-if="isReviewing">
        <div class="flex flex-col gap-1">
          <label
            for="ticket-draft-problem"
            class="text-xs uppercase text-n-slate-11"
          >
            {{ t('MEUS_TICKETS.DETAIL.PROBLEM') }}
          </label>
          <textarea
            id="ticket-draft-problem"
            v-model="draftProblem"
            rows="3"
            class="w-full text-sm rounded-lg border border-n-slate-6 bg-n-alpha-black1 focus:outline-none focus:border-n-brand p-3 resize-y text-n-slate-12"
          />
        </div>
        <div class="flex flex-col gap-1">
          <label
            for="ticket-draft-expected"
            class="text-xs uppercase text-n-slate-11"
          >
            {{ t('MEUS_TICKETS.APPROVAL.EXPECTED_EDITABLE') }}
          </label>
          <textarea
            id="ticket-draft-expected"
            v-model="draftExpected"
            rows="3"
            class="w-full text-sm rounded-lg border border-n-slate-6 bg-n-alpha-black1 focus:outline-none focus:border-n-brand p-3 resize-y text-n-slate-12"
          />
        </div>
      </template>
      <template v-else>
        <div>
          <p class="text-xs uppercase text-n-slate-11 mb-1">
            {{ t('MEUS_TICKETS.DETAIL.PROBLEM') }}
          </p>
          <p class="text-sm text-n-slate-12 whitespace-pre-wrap">
            {{ ticket.relatar_problema }}
          </p>
        </div>

        <div v-if="ticket.comportamento_esperado">
          <p class="text-xs uppercase text-n-slate-11 mb-1">
            {{ t('MEUS_TICKETS.DETAIL.EXPECTED') }}
          </p>
          <p class="text-sm text-n-slate-12 whitespace-pre-wrap">
            {{ ticket.comportamento_esperado }}
          </p>
        </div>
      </template>

      <details v-if="hasOriginalText" class="text-sm">
        <summary class="cursor-pointer text-xs uppercase text-n-slate-11">
          {{ t('MEUS_TICKETS.APPROVAL.ORIGINAL_TEXT') }}
        </summary>
        <div class="mt-2 flex flex-col gap-2 text-n-slate-11">
          <p v-if="ticket.original_problem" class="whitespace-pre-wrap">
            {{ ticket.original_problem }}
          </p>
          <p v-if="ticket.original_expected" class="whitespace-pre-wrap">
            {{ ticket.original_expected }}
          </p>
        </div>
      </details>

      <div>
        <p class="text-xs uppercase text-n-slate-11 mb-1">
          {{ t('MEUS_TICKETS.DETAIL.RESPONSE') }}
        </p>
        <div
          v-if="updates.length === 0"
          class="text-sm text-n-slate-11 bg-n-slate-2 border border-n-slate-6 rounded-lg p-3"
        >
          {{ t('MEUS_TICKETS.DETAIL.UPDATES_EMPTY') }}
        </div>
        <div
          v-else
          class="text-sm rounded-lg border border-n-slate-6 overflow-hidden"
        >
          <div
            class="grid grid-cols-[8rem_8rem_1fr] gap-2 px-3 py-2 bg-n-slate-2 text-xs uppercase text-n-slate-11 font-medium"
          >
            <span>{{ t('MEUS_TICKETS.DETAIL.UPDATES_COLUMN_WHEN') }}</span>
            <span>{{ t('MEUS_TICKETS.DETAIL.UPDATES_COLUMN_WHO') }}</span>
            <span>{{ t('MEUS_TICKETS.DETAIL.UPDATES_COLUMN_TEXT') }}</span>
          </div>
          <ul class="divide-y divide-n-slate-6">
            <li
              v-for="update in updates"
              :key="update.id"
              class="grid grid-cols-[8rem_8rem_1fr] gap-2 px-3 py-2 items-start bg-n-alpha-black1"
            >
              <span class="text-xs text-n-slate-11 pt-0.5">
                {{ formatUpdateTimestamp(update.created_at) }}
              </span>
              <span
                class="text-xs font-medium pt-0.5"
                :class="update.user_id ? 'text-n-slate-12' : 'text-n-teal-11'"
              >
                {{ update.actor_name }}
              </span>
              <span class="text-n-slate-12 whitespace-pre-wrap">
                {{ update.body }}
              </span>
            </li>
          </ul>
        </div>
      </div>

      <div
        v-if="isSyncPending"
        class="text-xs text-n-amber-11 bg-n-amber-2 border border-n-amber-6 rounded-lg p-3"
      >
        {{ t('MEUS_TICKETS.DETAIL.PENDING_SYNC') }}
      </div>

      <div
        v-if="isSyncFailed"
        class="text-xs text-n-ruby-11 bg-n-ruby-2 border border-n-ruby-6 rounded-lg p-3"
      >
        {{ t('MEUS_TICKETS.DETAIL.SYNC_FAILED') }}
        <span v-if="ticket.sync_error" class="block mt-1 text-n-slate-11">
          {{ ticket.sync_error }}
        </span>
      </div>

      <div class="flex flex-wrap gap-2">
        <Button
          v-if="ticket.message_id && ticket.conversation_display_id"
          type="button"
          variant="faded"
          color="slate"
          size="sm"
          icon="i-lucide-arrow-up-right"
          :label="t('MEUS_TICKETS.DETAIL.GO_TO_MESSAGE')"
          @click="goToMessage"
        />
        <Button
          v-if="isAdministrator && clickupUrl"
          type="button"
          variant="faded"
          color="slate"
          size="sm"
          icon="i-lucide-external-link"
          :label="t('MEUS_TICKETS.DETAIL.OPEN_IN_CLICKUP')"
          @click="openInClickup"
        />
      </div>

      <div
        v-if="isReviewing"
        class="flex flex-col gap-2 border-t border-n-weak pt-4"
      >
        <label
          for="ticket-rejection-reason"
          class="text-xs uppercase text-n-slate-11"
        >
          {{ t('MEUS_TICKETS.APPROVAL.REASON_LABEL') }}
        </label>
        <textarea
          id="ticket-rejection-reason"
          v-model="rejectionReason"
          rows="2"
          class="w-full text-sm rounded-lg border border-n-slate-6 bg-n-alpha-black1 focus:outline-none focus:border-n-brand p-3 resize-y text-n-slate-12"
        />
        <div class="flex flex-wrap justify-end gap-2">
          <Button
            type="button"
            variant="faded"
            color="ruby"
            size="sm"
            :disabled="!rejectionReason.trim() || uiFlags.decidingItem"
            :label="t('MEUS_TICKETS.APPROVAL.REJECT')"
            @click="rejectTicket"
          />
          <Button
            type="button"
            variant="faded"
            color="slate"
            size="sm"
            :disabled="!canSaveTexts || uiFlags.decidingItem"
            :label="t('MEUS_TICKETS.APPROVAL.SAVE')"
            @click="saveTexts"
          />
          <Button
            type="button"
            variant="solid"
            color="blue"
            size="sm"
            :is-loading="uiFlags.decidingItem"
            :disabled="!canSaveTexts || uiFlags.decidingItem"
            :label="t('MEUS_TICKETS.APPROVAL.APPROVE')"
            @click="approveTicket"
          />
        </div>
      </div>

      <div
        v-if="canComment"
        class="flex flex-col gap-2 border-t border-n-weak pt-4"
      >
        <label
          for="ticket-add-comment"
          class="text-xs uppercase text-n-slate-11"
        >
          {{ t('MEUS_TICKETS.DETAIL.ADD_COMMENT_LABEL') }}
        </label>
        <textarea
          id="ticket-add-comment"
          v-model="comment"
          rows="3"
          :placeholder="t('MEUS_TICKETS.DETAIL.ADD_COMMENT_PLACEHOLDER')"
          class="w-full text-sm rounded-lg border border-n-slate-6 bg-n-alpha-black1 focus:outline-none focus:border-n-brand p-3 resize-y text-n-slate-12"
        />
        <div class="flex justify-end">
          <Button
            type="button"
            variant="solid"
            color="blue"
            size="sm"
            :is-loading="uiFlags.addingComment"
            :disabled="!comment.trim() || uiFlags.addingComment"
            :label="t('MEUS_TICKETS.DETAIL.ADD_COMMENT_SUBMIT')"
            @click="submitComment"
          />
        </div>
      </div>
    </div>
  </Dialog>
</template>
