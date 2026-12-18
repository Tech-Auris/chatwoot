<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter, useStore } from 'dashboard/composables/store';

import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import {
  BaseTable,
  BaseTableRow,
  BaseTableCell,
} from 'dashboard/components-next/table';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import PageHeader from 'dashboard/components-next/page-header/PageHeader.vue';
import ToolbarRow from 'dashboard/components-next/toolbar-row/ToolbarRow.vue';
import TicketDetailDialog from 'dashboard/components-next/feedback/TicketDetailDialog.vue';
import { clickupTaskUrl } from 'dashboard/components-next/feedback/clickupTaskUrl';
import {
  ticketStatusBadgeClass,
  ticketStatusLabel,
} from 'dashboard/components-next/feedback/ticketStatus';
import { useTicketApproval } from 'dashboard/components-next/feedback/useTicketApproval';

// Meus Tickets. Renders every ticket the current user is allowed to see —
// TicketPolicy::Scope on the backend already trims the payload to "own for
// agent, everything for manager/admin", so this component doesn't need to
// duplicate that check; it only decides whether to show the "Agente" column
// and the (admin/manager-only) ClickUp link column.

const { t } = useI18n();
const store = useStore();

const records = useMapGetter('tickets/getRecords');
const meta = useMapGetter('tickets/getMeta');
const uiFlags = useMapGetter('tickets/getUIFlags');
const currentRole = useMapGetter('getCurrentRole');
const pendingApprovalCount = useMapGetter('tickets/getPendingApprovalCount');
const { canApprove } = useTicketApproval();

// Approvers (`tickets.approve`) see every ticket of the account too.
const isAdminOrManager = computed(
  () =>
    ['administrator', 'manager'].includes(currentRole.value) || canApprove.value
);

// ClickUp task links expose internal ops references (task id, workspace),
// so only administrators get that column — managers stay on the same "sees
// every ticket" scope for the rest of the row.
const isAdministrator = computed(() => currentRole.value === 'administrator');

const statusFilter = ref('');
// "Todos" / "Aguardando aprovação" tabs, for approvers.
const approvalTab = ref('');
const hideFinished = ref(false);
const currentPage = ref(1);
const detailDialogRef = ref(null);
const EMPTY_CELL = '—';

// Only three canonical statuses reach the frontend — the backend
// (Webhooks::Clickup::ProcessEventService) collapses ClickUp's ~7 raw
// statuses down to these before writing `clickup_status_name` on the
// ticket record.
const statusFilterOptions = computed(() => [
  { value: '', label: t('MEUS_TICKETS.FILTERS.ALL') },
  { value: 'aberto', label: t('MEUS_TICKETS.STATUS.ABERTO') },
  { value: 'em análise', label: t('MEUS_TICKETS.STATUS.EM_ANALISE') },
  { value: 'encerrado', label: t('MEUS_TICKETS.STATUS.ENCERRADO') },
]);

const tableHeaders = computed(() => {
  const headers = [
    t('MEUS_TICKETS.COLUMNS.DISPLAY_ID'),
    t('MEUS_TICKETS.COLUMNS.OPENED_AT'),
    t('MEUS_TICKETS.COLUMNS.PROBLEM'),
    t('MEUS_TICKETS.COLUMNS.STATUS'),
    t('MEUS_TICKETS.COLUMNS.RESPONSE'),
  ];
  if (isAdminOrManager.value) {
    headers.push(t('MEUS_TICKETS.COLUMNS.AGENT'));
  }
  if (isAdministrator.value) {
    headers.push(t('MEUS_TICKETS.COLUMNS.CLICKUP'));
  }
  return headers;
});

const fetch = async () => {
  await store.dispatch('tickets/fetchAll', {
    page: currentPage.value,
    status: statusFilter.value || undefined,
    approvalStatus: approvalTab.value || undefined,
    hideFinished: hideFinished.value,
  });
};

const openTicket = ticket => {
  detailDialogRef.value?.openWith(ticket);
};

watch([statusFilter, hideFinished, approvalTab], () => {
  currentPage.value = 1;
  fetch();
});

const onPageChange = page => {
  currentPage.value = page;
  fetch();
};

const approvalTabs = computed(() => [
  { value: '', label: t('MEUS_TICKETS.FILTERS.ALL') },
  {
    value: 'pending',
    label: t('MEUS_TICKETS.FILTERS.PENDING_APPROVAL', {
      count: pendingApprovalCount.value,
    }),
  },
]);

const decidedByText = ticket => {
  if (!ticket.approved_by || ticket.approval_status === 'not_required')
    return '';
  const params = { name: ticket.approved_by.name };
  return ticket.approval_status === 'rejected'
    ? t('MEUS_TICKETS.APPROVAL.REJECTED_BY_SHORT', params)
    : t('MEUS_TICKETS.APPROVAL.APPROVED_BY_SHORT', params);
};

const formatDate = timestamp => {
  if (!timestamp) return '';
  const date = new Date(timestamp);
  return date.toLocaleDateString(undefined, {
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
  });
};

const openClickupTask = (event, url) => {
  event.stopPropagation();
  if (url) window.open(url, '_blank');
};

onMounted(async () => {
  await fetch();
  // Visiting Meus Tickets clears the sidebar unread badge — the operator
  // is effectively acknowledging every recent notification.
  store.dispatch('tickets/markSeen');
});

// The user is still on the page but a websocket update just arrived: keep
// the badge quiet as long as they're looking at the list.
const clearUnread = () => store.dispatch('tickets/markSeen');
onUnmounted(clearUnread);
</script>

<template>
  <div class="flex flex-col flex-1 h-full min-w-0">
    <header class="flex flex-col gap-4 px-6 pt-6 pb-4">
      <PageHeader
        :title="t('MEUS_TICKETS.TITLE')"
        :description="t('MEUS_TICKETS.SUBTITLE')"
      />
      <ToolbarRow>
        <template #filters>
          <div v-if="canApprove" class="flex items-center gap-2">
            <Button
              v-for="tab in approvalTabs"
              :key="tab.value"
              type="button"
              size="sm"
              :variant="approvalTab === tab.value ? 'solid' : 'faded'"
              :color="approvalTab === tab.value ? 'blue' : 'slate'"
              :label="tab.label"
              @click="approvalTab = tab.value"
            />
          </div>
        </template>
        <template #actions>
          <label class="inline-flex items-center gap-2 text-sm text-n-slate-12">
            <input
              v-model="hideFinished"
              type="checkbox"
              class="size-4 rounded border-n-weak"
            />
            {{ t('MEUS_TICKETS.FILTERS.HIDE_FINISHED') }}
          </label>
          <div class="flex items-center gap-2">
            <span class="text-sm text-n-slate-11">
              {{ t('MEUS_TICKETS.FILTERS.STATUS') }}
            </span>
            <Select v-model="statusFilter" :options="statusFilterOptions" />
          </div>
        </template>
      </ToolbarRow>
    </header>

    <div class="flex-1 overflow-y-auto px-6 py-4">
      <div v-if="uiFlags.fetchingList" class="flex justify-center py-12">
        <Spinner class="text-n-brand" />
      </div>
      <BaseTable
        v-else
        :headers="tableHeaders"
        :items="records"
        :no-data-message="t('MEUS_TICKETS.EMPTY')"
      >
        <template #row="{ items }">
          <BaseTableRow
            v-for="ticket in items"
            :key="ticket.id"
            :item="ticket"
            class="cursor-pointer hover:bg-n-solid-2 transition-colors"
            @click="openTicket(ticket)"
          >
            <template #default>
              <BaseTableCell>
                <span
                  class="text-body-main font-medium text-n-slate-12 whitespace-nowrap"
                >
                  {{ ticket.display_id }}
                </span>
              </BaseTableCell>
              <BaseTableCell>
                <span class="text-body-main text-n-slate-11 whitespace-nowrap">
                  {{ formatDate(ticket.created_at) }}
                </span>
              </BaseTableCell>
              <BaseTableCell>
                <p class="text-body-main text-n-slate-12 line-clamp-2 max-w-md">
                  {{ ticket.relatar_problema }}
                </p>
              </BaseTableCell>
              <BaseTableCell>
                <span
                  class="inline-flex items-center px-2 py-0.5 rounded-full text-xs font-medium whitespace-nowrap"
                  :class="ticketStatusBadgeClass(ticket)"
                >
                  {{ ticketStatusLabel(ticket, t) }}
                </span>
                <p
                  v-if="decidedByText(ticket)"
                  class="mt-1 text-xs text-n-slate-11 whitespace-nowrap"
                >
                  {{ decidedByText(ticket) }}
                </p>
              </BaseTableCell>
              <BaseTableCell>
                <p
                  v-if="ticket.resposta_para_cliente"
                  class="text-body-main text-n-slate-11 line-clamp-2 max-w-md"
                >
                  {{ ticket.resposta_para_cliente }}
                </p>
                <span v-else class="text-n-slate-10">{{ EMPTY_CELL }}</span>
              </BaseTableCell>
              <BaseTableCell v-if="isAdminOrManager">
                <span class="text-body-main text-n-slate-11 whitespace-nowrap">
                  {{ ticket.user?.name || EMPTY_CELL }}
                </span>
              </BaseTableCell>
              <BaseTableCell v-if="isAdministrator">
                <Button
                  v-if="clickupTaskUrl(ticket)"
                  v-tooltip.top="ticket.clickup_task_id"
                  type="button"
                  variant="faded"
                  color="slate"
                  size="xs"
                  icon="i-lucide-external-link"
                  :label="ticket.clickup_task_id"
                  @click="
                    event => openClickupTask(event, clickupTaskUrl(ticket))
                  "
                />
                <span v-else class="text-n-slate-10">{{ EMPTY_CELL }}</span>
              </BaseTableCell>
            </template>
          </BaseTableRow>
        </template>
      </BaseTable>

      <PaginationFooter
        v-if="records.length > 0"
        class="mt-4"
        :current-page="meta.currentPage"
        :total-items="meta.totalCount"
        :items-per-page="meta.perPage"
        @update:current-page="onPageChange"
      />
    </div>

    <TicketDetailDialog ref="detailDialogRef" />
  </div>
</template>
