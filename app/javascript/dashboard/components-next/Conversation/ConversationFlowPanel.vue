<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { fromUnixTime, isToday } from 'date-fns';
import { useStore } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useAccount } from 'dashboard/composables/useAccount';
import { useEmitter } from 'dashboard/composables/emitter';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { messageStamp } from 'shared/helpers/timeHelper';
import { resolveDateFnsLocale } from 'dashboard/helper/dateFnsLocale';
import FlowsAPI from 'dashboard/api/flows';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import {
  endedReasonText,
  executionNextStep,
  executionSituation,
  flowEventText,
  formatFlowTime,
  holdsConversation,
  isConductingFlow,
  isWithSecretary,
} from './flowExecutionFormatters';

// "Fluxo" section of the conversation's right panel: the current execution,
// its timeline, the previous executions and the manual start. Runs are
// background work, like the Automations: several can run on a conversation and
// only one takes it over (AI off) to talk to the patient.
const props = defineProps({
  // The conversation display_id, as everywhere in the dashboard.
  conversationId: { type: [Number, String], required: true },
});

const i18n = useI18n();
const { t, locale } = i18n;
const store = useStore();
const { isAdmin, isManager } = useAdmin();
const { accountScopedRoute } = useAccount();

const current = ref(null);
const previous = ref([]);
const events = ref([]);
const availableFlows = ref([]);
const isLoading = ref(false);
const isStopping = ref(false);
const isStarting = ref(false);
const selectedFlowId = ref('');
const stopDialogRef = ref(null);

const fetchExecutions = async () => {
  const requestedId = props.conversationId;
  isLoading.value = true;
  try {
    const { data } = await FlowsAPI.getConversationExecutions(requestedId);
    // The agent may have switched conversations while this was loading.
    if (requestedId !== props.conversationId) return;
    current.value = data.current;
    previous.value = data.previous || [];
    events.value = data.events || [];
    availableFlows.value = data.available_flows || [];
  } finally {
    isLoading.value = false;
  }
};

watch(
  () => props.conversationId,
  () => {
    current.value = null;
    previous.value = [];
    events.value = [];
    availableFlows.value = [];
    selectedFlowId.value = '';
    fetchExecutions();
  },
  { immediate: true }
);

useEmitter(BUS_EVENTS.FLOW_EXECUTION_UPDATED, ({ conversationId }) => {
  if (String(conversationId) === String(props.conversationId)) {
    fetchExecutions();
  }
});

const withSecretary = computed(() => isWithSecretary(current.value));
const takesOver = computed(() => isConductingFlow(current.value));
const canOpenEditor = computed(() => isAdmin.value || isManager.value);
const canStart = computed(() => availableFlows.value.length > 0);

const situation = computed(() =>
  current.value ? executionSituation(i18n, current.value) : ''
);
const nextStep = computed(() =>
  current.value ? executionNextStep(i18n, current.value) : ''
);

const editorRoute = computed(() =>
  accountScopedRoute(
    'flows_edit',
    { flowId: current.value.flow_id },
    current.value.current_node ? { node: current.value.current_node.id } : {}
  )
);

const flowOptions = computed(() =>
  availableFlows.value.map(flow => ({
    value: flow.id,
    label:
      flow.status === 'testing'
        ? `${flow.name} ${t('FLOW_CONVERSATION.START.TESTING_SUFFIX')}`
        : flow.name,
  }))
);

const timelineTitle = computed(() =>
  current.value
    ? t('FLOW_CONVERSATION.TIMELINE.TITLE')
    : t('FLOW_CONVERSATION.TIMELINE.TITLE_LAST')
);

const timeline = computed(() =>
  events.value.map(event => ({
    id: event.id,
    time: isToday(fromUnixTime(event.created_at))
      ? formatFlowTime(event.created_at)
      : messageStamp(
          event.created_at,
          'd MMM, HH:mm',
          resolveDateFnsLocale(locale.value)
        ),
    text: flowEventText(i18n, event),
    failed: ['crm_action_failed', 'secretary_unavailable'].includes(event.kind),
  }))
);

// "29/11/2026, 14:32 · Um agente respondeu"
const previousSummary = execution =>
  [
    messageStamp(
      execution.started_at,
      'P, HH:mm',
      resolveDateFnsLocale(locale.value)
    ),
    endedReasonText(i18n, execution),
  ].join(' · ');

// Keeps the header badge and the reply-box warning in step right away; the
// cable event confirms it a moment later. A background run is not the
// conversation's `flow_execution`, so it leaves it alone.
const patchConversation = execution => {
  if (!holdsConversation(execution)) return;
  store.dispatch('updateConversationFlowExecution', {
    conversationId: Number(props.conversationId),
    flowExecution: execution.ended_at
      ? null
      : {
          id: execution.id,
          flow_id: execution.flow_id,
          flow_name: execution.flow_name,
          status: execution.status,
          waiting_for: execution.waiting_for,
          takeover: execution.takeover,
        },
  });
};

const apiError = (error, fallbackKey) => {
  const { error: message, reason } = error?.response?.data || {};
  const reasonKey = `FLOW_CONVERSATION.START_ERRORS.${String(reason).toUpperCase()}`;
  if (reason && i18n.te(reasonKey)) return t(reasonKey);
  return message || t(fallbackKey);
};

const openStopDialog = () => stopDialogRef.value?.open();

const stopFlow = async () => {
  isStopping.value = true;
  try {
    const { data } = await FlowsAPI.stopExecution(current.value.id);
    patchConversation(data);
    stopDialogRef.value?.close();
    useAlert(t('FLOW_CONVERSATION.STOP_DIALOG.SUCCESS'));
    await fetchExecutions();
  } catch (error) {
    useAlert(apiError(error, 'FLOW_CONVERSATION.STOP_DIALOG.ERROR'));
  } finally {
    isStopping.value = false;
  }
};

const startFlow = async () => {
  if (!selectedFlowId.value) return;
  isStarting.value = true;
  try {
    const { data } = await FlowsAPI.startInConversation(
      props.conversationId,
      selectedFlowId.value
    );
    patchConversation(data);
    selectedFlowId.value = '';
    useAlert(t('FLOW_CONVERSATION.START.SUCCESS'));
    await fetchExecutions();
  } catch (error) {
    useAlert(apiError(error, 'FLOW_CONVERSATION.START.ERROR'));
  } finally {
    isStarting.value = false;
  }
};
</script>

<template>
  <div class="flex flex-col gap-4 px-4 pb-4">
    <div
      v-if="isLoading && !current && !events.length"
      class="flex justify-center py-4"
    >
      <Spinner />
    </div>
    <template v-else>
      <section class="flex flex-col gap-2">
        <h4 class="m-0 text-xs font-medium text-n-slate-11">
          {{ t('FLOW_CONVERSATION.CURRENT.TITLE') }}
        </h4>
        <div
          v-if="current"
          data-test="flow-current"
          class="flex flex-col gap-2 px-3 py-2 border rounded-lg border-n-weak"
        >
          <div class="flex items-center gap-1.5 min-w-0">
            <span class="i-lucide-zap size-3.5 flex-shrink-0 text-n-blue-11" />
            <span class="text-sm font-medium truncate text-n-slate-12">
              {{ current.flow_name }}
            </span>
            <span
              v-if="current.flow_version_number"
              class="text-xs flex-shrink-0 text-n-slate-11"
            >
              {{
                t('FLOW_CONVERSATION.CURRENT.VERSION', {
                  number: current.flow_version_number,
                })
              }}
            </span>
            <span
              v-if="current.test"
              class="px-1.5 py-0.5 text-[11px] font-medium rounded flex-shrink-0 bg-n-amber-3 text-n-amber-11"
            >
              {{ t('FLOW_CONVERSATION.CURRENT.TEST_BADGE') }}
            </span>
          </div>
          <div class="flex flex-wrap items-center gap-1.5">
            <span
              data-test="flow-situation"
              class="px-1.5 py-0.5 text-[11px] font-medium rounded"
              :class="
                withSecretary
                  ? 'bg-n-teal-3 text-n-teal-11'
                  : 'bg-n-blue-3 text-n-blue-11'
              "
            >
              {{ situation }}
            </span>
            <span
              v-if="!withSecretary"
              data-test="flow-takeover"
              class="px-1.5 py-0.5 text-[11px] font-medium rounded"
              :class="
                takesOver
                  ? 'bg-n-amber-3 text-n-amber-11'
                  : 'bg-n-slate-3 text-n-slate-11'
              "
            >
              {{
                takesOver
                  ? t('FLOW_CONVERSATION.CURRENT.TAKEOVER')
                  : t('FLOW_CONVERSATION.CURRENT.BACKGROUND')
              }}
            </span>
          </div>
          <span v-if="current.current_node" class="text-xs text-n-slate-12">
            {{
              t('FLOW_CONVERSATION.CURRENT.CURRENT_NODE', {
                name: current.current_node.name,
              })
            }}
          </span>
          <span
            v-if="nextStep"
            data-test="flow-next-step"
            class="text-xs text-n-slate-11"
          >
            {{ nextStep }}
          </span>
          <div class="flex flex-wrap items-center gap-2 pt-1">
            <Button
              data-test="flow-stop"
              :label="t('FLOW_CONVERSATION.ACTIONS.STOP')"
              icon="i-lucide-circle-stop"
              size="xs"
              color="ruby"
              variant="faded"
              @click="openStopDialog"
            />
            <router-link
              v-if="canOpenEditor"
              :to="editorRoute"
              class="inline-flex items-center gap-1 text-xs text-n-slate-11 hover:text-n-slate-12"
            >
              <span class="i-lucide-external-link size-3" />
              {{ t('FLOW_CONVERSATION.ACTIONS.OPEN_EDITOR') }}
            </router-link>
          </div>
        </div>
        <p v-else class="m-0 text-xs text-n-slate-11">
          {{ t('FLOW_CONVERSATION.CURRENT.EMPTY') }}
        </p>
      </section>

      <section
        v-if="canStart"
        data-test="flow-start"
        class="flex flex-col gap-2"
      >
        <h4 class="m-0 text-xs font-medium text-n-slate-11">
          {{ t('FLOW_CONVERSATION.START.TITLE') }}
        </h4>
        <div class="flex items-center gap-2">
          <div class="flex-1 min-w-0 [&>div]:w-full [&_select]:w-full">
            <Select
              v-model="selectedFlowId"
              :options="flowOptions"
              :placeholder="t('FLOW_CONVERSATION.START.PLACEHOLDER')"
            />
          </div>
          <Button
            :label="t('FLOW_CONVERSATION.START.BUTTON')"
            size="sm"
            :is-loading="isStarting"
            :disabled="!selectedFlowId"
            @click="startFlow"
          />
        </div>
      </section>

      <section v-if="current || events.length" class="flex flex-col gap-2">
        <h4 class="m-0 text-xs font-medium text-n-slate-11">
          {{ timelineTitle }}
        </h4>
        <ol
          v-if="timeline.length"
          class="flex flex-col gap-1.5 p-0 m-0 list-none border-s border-n-weak"
        >
          <li
            v-for="item in timeline"
            :key="item.id"
            class="flex gap-2 ps-2 text-xs"
          >
            <span class="flex-shrink-0 tabular-nums text-n-slate-10">
              {{ item.time }}
            </span>
            <span
              class="min-w-0 break-words"
              :class="item.failed ? 'text-n-ruby-11' : 'text-n-slate-12'"
            >
              {{ item.text }}
            </span>
          </li>
        </ol>
        <p v-else class="m-0 text-xs text-n-slate-11">
          {{ t('FLOW_CONVERSATION.TIMELINE.EMPTY') }}
        </p>
      </section>

      <section v-if="previous.length" class="flex flex-col gap-2">
        <h4 class="m-0 text-xs font-medium text-n-slate-11">
          {{ t('FLOW_CONVERSATION.PREVIOUS.TITLE') }}
        </h4>
        <ul class="flex flex-col gap-1.5 p-0 m-0 list-none">
          <li
            v-for="execution in previous"
            :key="execution.id"
            class="flex flex-col gap-0.5 px-3 py-2 border rounded-lg border-n-weak"
          >
            <div class="flex items-center justify-between gap-2 min-w-0">
              <span class="text-xs font-medium truncate text-n-slate-12">
                {{ execution.flow_name }}
              </span>
              <span
                v-if="execution.test"
                class="px-1.5 py-0.5 text-[11px] font-medium rounded flex-shrink-0 bg-n-amber-3 text-n-amber-11"
              >
                {{ t('FLOW_CONVERSATION.CURRENT.TEST_BADGE') }}
              </span>
            </div>
            <span class="text-[11px] text-n-slate-11">
              {{ previousSummary(execution) }}
            </span>
          </li>
        </ul>
      </section>
    </template>

    <Dialog
      ref="stopDialogRef"
      type="alert"
      :title="t('FLOW_CONVERSATION.STOP_DIALOG.TITLE')"
      :description="t('FLOW_CONVERSATION.STOP_DIALOG.DESCRIPTION')"
      :confirm-button-label="t('FLOW_CONVERSATION.STOP_DIALOG.CONFIRM')"
      :is-loading="isStopping"
      @confirm="stopFlow"
    />
  </div>
</template>
