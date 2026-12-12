<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { conversationUrl, frontendURL } from 'dashboard/helper/URLHelper';
import { messageStamp } from 'shared/helpers/timeHelper';
import { resolveDateFnsLocale } from 'dashboard/helper/dateFnsLocale';
import Button from 'dashboard/components-next/button/Button.vue';
import {
  endedReasonText,
  flowTimelineItem,
  isFailedFlowEvent,
} from 'dashboard/components-next/Conversation/flowExecutionFormatters';
import {
  executionDuration,
  executionNodeStates,
  isUnfinished,
  statusLabel,
  statusStyle,
} from './executionHelpers';
import ExecutionCanvas from './ExecutionCanvas.vue';

const props = defineProps({
  execution: { type: Object, required: true },
  isStopping: { type: Boolean, default: false },
});

const emit = defineEmits(['stop']);

const i18n = useI18n();
const { t, locale } = i18n;
const { accountId } = useAccount();

const canvasRef = ref(null);
const focusedNodeId = ref(null);

const dateLocale = computed(() => resolveDateFnsLocale(locale.value));
const stamp = time => messageStamp(time, 'd MMM, HH:mm:ss', dateLocale.value);

const events = computed(() => props.execution.events || []);
const style = computed(() => statusStyle(props.execution.status));
const unfinished = computed(() => isUnfinished(props.execution));

const startedBy = computed(() => {
  const key = `FLOW_CONVERSATION.STARTED_BY.${String(props.execution.started_by).toUpperCase()}`;
  return i18n.te(key) ? t(key) : props.execution.started_by;
});

const conversationLink = computed(() => {
  const id = props.execution.conversation_display_id;
  return id
    ? frontendURL(conversationUrl({ accountId: accountId.value, id }))
    : '';
});

const nodeStates = computed(() =>
  executionNodeStates(props.execution, events.value, isFailedFlowEvent)
);

const timeline = computed(() =>
  events.value.map(event => flowTimelineItem(i18n, event, dateLocale.value))
);

const focusNode = nodeId => {
  if (!nodeId) return;
  focusedNodeId.value = nodeId;
  canvasRef.value?.focusNode(nodeId);
};
</script>

<template>
  <div class="flex flex-col flex-1 min-w-0 min-h-0">
    <header
      class="flex items-start gap-4 px-4 py-3 border-b border-n-weak bg-n-solid-1"
    >
      <div class="flex flex-col flex-1 min-w-0 gap-1">
        <div class="flex flex-wrap items-center gap-2">
          <span
            data-test="execution-detail-status"
            class="flex items-center gap-1 text-sm font-medium"
            :class="style.text"
          >
            <span class="size-4" :class="style.icon" />
            {{ statusLabel(t, execution.status) }}
          </span>
          <span
            v-if="execution.flow_version_number"
            class="text-xs text-n-slate-11"
          >
            {{
              t('FLOW_EDITOR.EXECUTIONS.VERSION', {
                number: execution.flow_version_number,
              })
            }}
          </span>
          <span
            v-if="execution.test"
            class="px-1.5 py-0.5 text-xxs font-medium rounded bg-n-amber-3 text-n-amber-11"
          >
            {{ t('FLOW_EDITOR.EXECUTIONS.TEST_BADGE') }}
          </span>
          <span class="text-sm text-n-slate-12">
            {{
              execution.contact?.name || t('FLOW_EDITOR.EXECUTIONS.NO_CONTACT')
            }}
          </span>
          <a
            v-if="conversationLink"
            :href="conversationLink"
            target="_blank"
            rel="noopener noreferrer"
            class="inline-flex items-center gap-1 text-xs text-n-blue-11 hover:underline"
          >
            {{
              t('FLOW_EDITOR.EXECUTIONS.CONVERSATION', {
                id: execution.conversation_display_id,
              })
            }}
            <span class="i-lucide-external-link size-3" />
          </a>
        </div>
        <div
          class="flex flex-wrap items-center text-xs gap-x-3 gap-y-1 text-n-slate-11"
        >
          <span>
            {{
              t('FLOW_EDITOR.EXECUTIONS.STARTED_AT', {
                time: stamp(execution.started_at),
              })
            }}
          </span>
          <span v-if="execution.ended_at">
            {{
              t('FLOW_EDITOR.EXECUTIONS.ENDED_AT', {
                time: stamp(execution.ended_at),
              })
            }}
          </span>
          <span>
            {{
              t('FLOW_EDITOR.EXECUTIONS.DURATION', {
                duration: executionDuration(t, execution),
              })
            }}
          </span>
          <span>
            {{ t('FLOW_EDITOR.EXECUTIONS.STARTED_BY', { origin: startedBy }) }}
          </span>
        </div>
        <p
          v-if="unfinished && execution.current_node"
          class="mb-0 text-xs text-n-slate-12"
        >
          {{
            t('FLOW_CONVERSATION.CURRENT.CURRENT_NODE', {
              name: execution.current_node.name,
            })
          }}
        </p>
        <p
          v-else-if="execution.ended_at"
          data-test="execution-ended-reason"
          class="mb-0 text-xs text-n-slate-12"
        >
          {{ endedReasonText(i18n, execution) }}
        </p>
      </div>
      <Button
        v-if="unfinished"
        data-test="execution-stop"
        faded
        ruby
        sm
        icon="i-lucide-circle-stop"
        :label="t('FLOW_EDITOR.EXECUTIONS.STOP')"
        :is-loading="isStopping"
        @click="emit('stop')"
      />
    </header>

    <div class="flex flex-1 min-h-0">
      <div class="relative flex-1 min-w-0">
        <ExecutionCanvas
          v-if="execution.graph"
          ref="canvasRef"
          :graph="execution.graph"
          :visited="nodeStates.visited"
          :failed="nodeStates.failed"
          :current="nodeStates.current"
          :focused-node-id="focusedNodeId"
        />
      </div>
      <aside
        class="flex flex-col min-h-0 border-s w-96 border-n-weak bg-n-solid-1"
      >
        <h4 class="px-4 pt-3 pb-2 m-0 text-xs font-medium text-n-slate-11">
          {{ t('FLOW_EDITOR.EXECUTIONS.LOG_TITLE') }}
        </h4>
        <ol
          v-if="timeline.length"
          data-test="execution-log"
          class="flex flex-col flex-1 min-h-0 gap-0.5 px-2 pb-3 m-0 overflow-y-auto list-none"
        >
          <li v-for="item in timeline" :key="item.id">
            <button
              type="button"
              class="flex w-full gap-2 px-2 py-1 text-xs text-start rounded-md"
              :class="[
                item.nodeId ? 'hover:bg-n-alpha-2' : 'cursor-default',
                item.nodeId && item.nodeId === focusedNodeId
                  ? 'bg-n-alpha-2'
                  : '',
              ]"
              @click="focusNode(item.nodeId)"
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
            </button>
          </li>
        </ol>
        <p v-else class="px-4 m-0 text-xs text-n-slate-11">
          {{ t('FLOW_EDITOR.EXECUTIONS.LOG_EMPTY') }}
        </p>
      </aside>
    </div>
  </div>
</template>
