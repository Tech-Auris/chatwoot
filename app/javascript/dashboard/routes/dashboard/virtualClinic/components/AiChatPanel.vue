<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useEmitter } from 'dashboard/composables/emitter';
import { useMessageFormatter } from 'shared/composables/useMessageFormatter';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ChatChart from './ChatChart.vue';
import RoutineProposalCard from './RoutineProposalCard.vue';
import PendingActionCard from './PendingActionCard.vue';
import LockedButton from './hub/LockedButton.vue';
import HelenaNews from './HelenaNews.vue';
import PersonaInfo from './PersonaInfo.vue';
import { roleText, subtitleText } from '../teamStatus';
import AgentAvatar from './team/AgentAvatar.vue';
import AgentActivityBar from './team/AgentActivityBar.vue';
import { clearFailed, loadActivity } from '../activityStore';
import { useMemoryPanel } from '../composables/useMemoryPanel';

const props = defineProps({
  member: { type: Object, required: true },
  // Open alerts of this teammate: shown on top and acknowledged on open.
  alertCount: { type: Number, default: 0 },
  // The manager's news for this person (notifications, new version).
  news: { type: Object, default: null },
  // The whole AI team (the ⓘ names who this teammate can ask).
  team: { type: Array, default: () => [] },
  // A question picked in the ⓘ of the team list, left in the field (not sent).
  question: { type: String, default: '' },
  // Padrão-only features shown with a padlock (`ai_team.locks`).
  locks: { type: Object, default: () => ({}) },
});
const emit = defineEmits(['asked']);

const { t, te } = useI18n();
const { formatMessage } = useMessageFormatter();

const messages = ref([]);
const alerts = ref([]);
// Messages already in the thread when it was opened: alerts and news go
// right after them, and everything said afterwards goes below.
const openedCount = ref(0);
const draft = ref('');
const notice = ref('');
const list = ref(null);
const input = ref(null);

const persona = computed(() => props.member.persona);
const isThinking = computed(() =>
  messages.value.some(message => message.status === 'pending')
);
// One timeline, top to bottom: earlier history, alerts, news, then the new talk.
const timeline = computed(() => {
  const asItem = message => ({ key: message.id, message });
  return [
    ...messages.value.slice(0, openedCount.value).map(asItem),
    ...alerts.value.map(alert => ({ key: `alert-${alert.id}`, alert })),
    ...(props.news ? [{ key: 'news', news: props.news }] : []),
    ...messages.value.slice(openedCount.value).map(asItem),
  ];
});
const roleLabel = computed(() => roleText(props.member, t));
// The memory column of the Equipe screen (only there: the internal chat).
const route = useRoute();
const memory = useMemoryPanel();
const inTeamScreen = computed(() =>
  String(route.name || '').startsWith('internal_chat')
);

const scrollToBottom = async () => {
  await nextTick();
  if (list.value) list.value.scrollTop = list.value.scrollHeight;
};

// What the teammate raised her hand for, as her latest words, until seen.
const loadAlerts = async () => {
  if (!props.alertCount) return;
  const { data } = await VirtualClinicAPI.getAlerts();
  alerts.value = data.alerts.filter(alert => alert.persona === persona.value);
  scrollToBottom();
  await VirtualClinicAPI.acknowledgeAlerts(persona.value);
};

const toolLabel = name => {
  const key = `VIRTUAL_CLINIC.TOOLS.${name.toUpperCase()}`;
  return te(key) ? t(key) : name;
};
// What came with an answer: charts, and routines the AI proposed.
const CHART_TYPES = ['bar', 'line'];
const chartsOf = message =>
  (message.attachments || []).filter(item => CHART_TYPES.includes(item.type));
const proposalsOf = message =>
  (message.attachments || []).filter(item => item.type === 'routine_proposal');

// Who this teammate handed the question to (T15), as runs of kind handoff.
const handoffsOf = message =>
  (message.attachments || []).filter(item => item.type === 'handoff');

// Pin a chart to the panel (T14): the server keeps the query, not the numbers.
const pinned = ref({});
const pin = async (message, index) => {
  await VirtualClinicAPI.pinChart(message.id, index);
  pinned.value[`${message.id}-${index}`] = true;
};

// Writes the teammate asked for (T10): the card holds only the id; the
// current state (and the one-use token) comes from the server.
const pendingActions = ref({});
const actionIdsOf = message =>
  (message.attachments || [])
    .filter(item => item.type === 'pending_action')
    .map(item => item.id);
const actionsOf = message =>
  actionIdsOf(message)
    .map(id => pendingActions.value[id])
    .filter(Boolean);
const loadPendingActions = async () => {
  const ids = messages.value
    .flatMap(actionIdsOf)
    .filter(id => !pendingActions.value[id]);
  if (!ids.length) return;
  const { data } = await VirtualClinicAPI.getPendingActions({ ids });
  data.pending_actions.forEach(action => {
    pendingActions.value[action.id] = action;
  });
};
watch(messages, loadPendingActions, { deep: true });

// The footer "Fontes" (T11): tools and periods, as the server built them.
const shortDate = iso => iso.split('-').reverse().join('/');
const sourcesOf = message => {
  const footer = (message.attachments || []).find(
    item => item.type === 'sources'
  );
  if (!footer) return '';
  return footer.items
    .map(item =>
      item.from
        ? t('VIRTUAL_CLINIC.CHAT.SOURCE_PERIOD', {
            tool: toolLabel(item.tool),
            from: shortDate(item.from),
            to: shortDate(item.to),
          })
        : t('VIRTUAL_CLINIC.CHAT.SOURCE_NOW', { tool: toolLabel(item.tool) })
    )
    .join(' · ');
};

// "perguntar_secretary" → the name of that teammate.
const teammateName = tool =>
  props.team.find(m => `perguntar_${m.persona}` === tool)?.name || '';
// The same labels as the activity bar (older answers: the tool names).
const toolsUsed = message =>
  [
    ...new Set(
      (message.tool_calls || []).map(call =>
        call.label_key
          ? t(call.label_key, { name: teammateName(call.name) })
          : toolLabel(call.name)
      )
    ),
  ].join(' · ');

// The conversation, for "what the agents are doing" (T01c).
const threadId = ref(null);

const send = async content => {
  const text = content.trim();
  if (!text || isThinking.value) return;
  notice.value = '';
  clearFailed('ai_thread', threadId.value);
  try {
    const { data } = await VirtualClinicAPI.sendMessage(persona.value, text);
    draft.value = '';
    messages.value.push(...data.messages);
    scrollToBottom();
  } catch (error) {
    notice.value =
      error.response?.status === 429
        ? t('VIRTUAL_CLINIC.CHAT.DAILY_LIMIT')
        : t('VIRTUAL_CLINIC.CHAT.SEND_ERROR');
  }
};

// A sample question from the ⓘ waits in the field for the person to send.
const fillDraft = async question => {
  draft.value = question;
  await nextTick();
  input.value?.focus();
};
const focusInput = () => input.value?.focus();

const askPicked = () => {
  if (!props.question) return;
  fillDraft(props.question);
  emit('asked');
};
watch(() => props.question, askPicked);

const load = async () => {
  notice.value = '';
  const { data } = await VirtualClinicAPI.getThread(persona.value);
  messages.value = data.messages;
  threadId.value = data.thread_id;
  loadActivity(data.thread_id).catch(() => {});
  openedCount.value = data.messages.length;
  scrollToBottom();
  loadAlerts();
  askPicked();
};
watch(persona, load, { immediate: true });

// "Tentar de novo" in the activity bar: the last question again.
const retryLast = () => {
  clearFailed('ai_thread', threadId.value);
  const question = [...messages.value]
    .reverse()
    .find(item => item.role === 'user');
  if (question) send(question.content);
};

const retry = message => {
  const index = messages.value.indexOf(message);
  const question = messages.value
    .slice(0, index)
    .reverse()
    .find(item => item.role === 'user');
  if (question) send(question.content);
};

// Stop: the answer being written ends before its next tool call.
const stopping = ref(false);
const stop = async () => {
  const pending = messages.value.find(message => message.status === 'pending');
  if (!pending || stopping.value) return;
  stopping.value = true;
  try {
    await VirtualClinicAPI.stopAnswer(persona.value, pending.id);
  } finally {
    stopping.value = false;
  }
};

const reset = async () => {
  const { data } = await VirtualClinicAPI.resetThread(persona.value);
  threadId.value = data?.thread_id || null;
  messages.value = [];
  openedCount.value = 0;
  notice.value = '';
};

const onKeydown = event => {
  if (event.key === 'Enter' && !event.shiftKey) {
    event.preventDefault();
    send(draft.value);
  }
};

// While the answer is written: the text so far, and which tool is in use.
const patchPending = (id, patch) => {
  const message = messages.value.find(item => item.id === id);
  if (message?.status !== 'pending') return;
  Object.assign(message, patch);
  scrollToBottom();
};
useEmitter('virtualClinicMessageDelta', data =>
  patchPending(data.id, { content: data.content })
);

// A routine or task of this teammate wrote here on its own.
useEmitter('virtualClinicMessageCreated', data => {
  if (data.persona !== persona.value) return;
  if (messages.value.some(message => message.id === data.id)) return;
  messages.value.push(data);
  scrollToBottom();
});

useEmitter('virtualClinicMessageUpdated', data => {
  const index = messages.value.findIndex(message => message.id === data.id);
  if (index === -1) return;
  messages.value.splice(index, 1, data);
  scrollToBottom();
});
</script>

<template>
  <section class="flex flex-col w-full h-full bg-n-solid-1">
    <header class="flex items-center gap-3 px-4 py-3 border-b border-n-weak">
      <AgentAvatar :member="member" :size="36" />
      <div class="flex flex-col min-w-0">
        <span
          class="flex items-center gap-1.5 text-sm font-semibold text-n-slate-12"
        >
          {{ member.name }}
          <span
            class="px-1.5 py-px text-xs font-normal rounded-md bg-n-alpha-2 text-n-slate-11"
          >
            {{ member.title || roleLabel }}
          </span>
          <span
            class="px-1.5 py-px text-xs font-medium rounded-md bg-n-brand/10 text-n-brand"
          >
            {{ t('VIRTUAL_CLINIC.TEAM.AI') }}
          </span>
        </span>
        <span class="text-xs truncate text-n-slate-11">
          {{ subtitleText(member, t) }}
        </span>
      </div>
      <span class="flex ml-auto">
        <PersonaInfo
          :member="member"
          :team="team"
          chat-enabled
          @ask="fillDraft"
          @chat="focusInput"
        />
      </span>
      <Button
        :label="t('VIRTUAL_CLINIC.CHAT.NEW')"
        icon="i-lucide-rotate-ccw"
        variant="ghost"
        size="xs"
        @click="reset"
      />
      <Button
        v-if="inTeamScreen"
        icon="i-lucide-brain"
        :variant="memory.open.value ? 'faded' : 'ghost'"
        color="slate"
        size="xs"
        :title="t('VIRTUAL_CLINIC.TEAM.MEMORY_TOGGLE')"
        data-test="memory-toggle"
        @click="memory.toggle"
      />
    </header>

    <div ref="list" class="flex-1 overflow-y-auto">
      <div class="flex flex-col gap-3 p-4 w-full max-w-4xl mx-auto">
        <template
          v-for="{ key, message, alert, news: itemNews } in timeline"
          :key="key"
        >
          <div
            v-if="alert"
            class="self-start max-w-[92%] px-3 py-2 text-sm border rounded-2xl rounded-bl-sm border-n-amber-5 bg-n-amber-2 text-n-amber-12"
          >
            <p class="font-medium">
              {{ t('VIRTUAL_CLINIC.CHAT.ALERT', { message: alert.message }) }}
            </p>
            <ul
              v-if="alert.payload.patients?.length"
              class="pl-5 mt-1 list-disc text-n-slate-12"
            >
              <li
                v-for="patient in alert.payload.patients"
                :key="patient.conversation_id"
              >
                {{
                  t('VIRTUAL_CLINIC.CHAT.ALERT_PATIENT', {
                    name: patient.name || t('VIRTUAL_CLINIC.CHAT.NO_NAME'),
                    id: patient.conversation_id,
                    minutes: patient.waiting_minutes,
                  })
                }}
              </li>
            </ul>
            <ul
              v-if="alert.payload.inboxes?.length"
              class="pl-5 mt-1 list-disc text-n-slate-12"
            >
              <li v-for="inbox in alert.payload.inboxes" :key="inbox.name">
                {{
                  inbox.reason === 'disconnected'
                    ? t('VIRTUAL_CLINIC.CHAT.ALERT_DISCONNECTED', {
                        name: inbox.name,
                      })
                    : t('VIRTUAL_CLINIC.CHAT.ALERT_SILENT', {
                        name: inbox.name,
                        hours: inbox.hours,
                      })
                }}
              </li>
            </ul>
          </div>
          <HelenaNews
            v-else-if="itemNews"
            class="self-start max-w-[92%]"
            :notifications="itemNews.notifications"
            :release="itemNews.release"
          />
          <div
            v-else-if="message.role === 'user'"
            class="flex flex-col items-end self-end max-w-[80%] gap-0.5"
          >
            <span
              v-if="message.run_id"
              class="flex items-center gap-1 text-xs text-n-slate-10"
              data-run-badge
            >
              <Icon icon="i-lucide-repeat" class="size-3" />
              {{ t('VIRTUAL_CLINIC.ROUTINES.FROM_RUN') }}
            </span>
            <p
              class="px-3 py-2 text-sm text-white rounded-2xl rounded-br-sm bg-n-brand whitespace-pre-wrap"
            >
              {{ message.content }}
            </p>
          </div>
          <div
            v-else-if="message.status === 'pending' && message.content"
            class="self-start max-w-[92%] px-3 py-2 text-sm rounded-2xl rounded-bl-sm bg-n-alpha-2 text-n-slate-12"
          >
            <div
              v-dompurify-html="formatMessage(message.content, false, false)"
              class="leading-relaxed [&_ol]:list-decimal [&_ol]:pl-5 [&_ul]:list-disc [&_ul]:pl-5"
            />
            <span
              class="inline-block w-1.5 h-3.5 align-middle animate-pulse bg-n-slate-10"
            />
          </div>
          <div
            v-else-if="message.status === 'pending'"
            class="self-start px-3 py-2 rounded-2xl rounded-bl-sm bg-n-alpha-2 text-n-slate-11"
            :aria-label="
              t('VIRTUAL_CLINIC.CHAT.THINKING', { name: member.name })
            "
            data-thinking
          >
            <Icon icon="i-lucide-ellipsis" class="size-4 animate-pulse" />
          </div>
          <div
            v-else-if="message.status === 'cancelled'"
            class="self-start max-w-[92%] px-3 py-2 text-sm rounded-2xl rounded-bl-sm bg-n-alpha-2 text-n-slate-11"
            data-cancelled
          >
            <div
              v-dompurify-html="
                formatMessage(message.content || '', false, false)
              "
              class="leading-relaxed"
            />
            <span class="flex items-center gap-1 mt-1 text-xs text-n-slate-10">
              <Icon icon="i-lucide-circle-stop" class="size-3" />
              {{ t('VIRTUAL_CLINIC.CHAT.STOPPED') }}
            </span>
          </div>
          <div
            v-else-if="message.status === 'failed'"
            class="self-start max-w-[92%] px-3 py-2 text-sm rounded-2xl rounded-bl-sm bg-n-ruby-2 text-n-ruby-11"
          >
            <p>{{ message.content }}</p>
            <button
              type="button"
              class="mt-1 text-xs font-medium underline"
              @click="retry(message)"
            >
              {{ t('VIRTUAL_CLINIC.CHAT.RETRY') }}
            </button>
          </div>
          <div
            v-else
            class="self-start max-w-[92%] px-3 py-2 text-sm rounded-2xl rounded-bl-sm bg-n-alpha-2 text-n-slate-12"
          >
            <div
              v-dompurify-html="
                formatMessage(message.content || '', false, false)
              "
              class="leading-relaxed [&_ol]:list-decimal [&_ol]:pl-5 [&_ul]:list-disc [&_ul]:pl-5 [&_table]:w-full [&_table]:my-2 [&_td]:px-1.5 [&_td]:py-0.5 [&_td]:border-b [&_td]:border-n-weak [&_th]:px-1.5 [&_th]:text-left"
            />
            <template
              v-for="(chart, index) in chartsOf(message)"
              :key="`chart-${message.id}-${index}`"
            >
              <ChatChart :chart="chart" />
              <LockedButton
                feature="pin_chart"
                :locked="locks.pin_chart === true"
                :disabled="pinned[`${message.id}-${index}`]"
                icon="i-lucide-pin"
                variant="ghost"
                size="xs"
                :label="
                  pinned[`${message.id}-${index}`]
                    ? t('VIRTUAL_CLINIC.PINS.PINNED')
                    : t('VIRTUAL_CLINIC.PINS.PIN')
                "
                data-pin
                @click="pin(message, index)"
              />
            </template>
            <RoutineProposalCard
              v-for="(proposal, index) in proposalsOf(message)"
              :key="`routine-${message.id}-${index}`"
              :proposal="proposal"
            />
            <PendingActionCard
              v-for="action in actionsOf(message)"
              :key="`action-${action.id}`"
              :action="action"
              :agent-name="member.name"
              @decided="data => (pendingActions[data.id] = data)"
            />
            <p
              v-for="handoff in handoffsOf(message)"
              :key="`handoff-${handoff.run_id}`"
              class="flex items-center gap-1 mt-2 text-xs"
              :class="
                handoff.status === 'done' ? 'text-n-slate-11' : 'text-n-ruby-11'
              "
              data-handoff
            >
              <Icon icon="i-lucide-corner-down-right" class="size-3" />
              {{
                handoff.status === 'done'
                  ? t('VIRTUAL_CLINIC.CHAT.HANDOFF_DONE', {
                      name: handoff.to_name,
                    })
                  : t('VIRTUAL_CLINIC.CHAT.HANDOFF_FAILED', {
                      name: handoff.to_name,
                    })
              }}
            </p>
            <p
              v-if="sourcesOf(message)"
              class="flex items-start gap-1 mt-2 text-xs text-n-slate-10"
              data-sources
            >
              <Icon icon="i-lucide-database" class="size-3 mt-0.5 shrink-0" />
              {{
                t('VIRTUAL_CLINIC.CHAT.SOURCES', { items: sourcesOf(message) })
              }}
            </p>
            <p
              v-else-if="message.tool_calls?.length"
              class="flex items-center gap-1 mt-2 text-xs text-n-slate-10"
            >
              <Icon icon="i-lucide-database" class="size-3" />
              {{
                t('VIRTUAL_CLINIC.CHAT.CONSULTED', {
                  tools: toolsUsed(message),
                })
              }}
            </p>
          </div>
        </template>
      </div>
    </div>

    <AgentActivityBar
      :thread-id="threadId"
      :team="team"
      :stopping="stopping"
      @stop="stop"
      @retry="retryLast"
    />
    <div class="flex flex-wrap gap-1.5 px-4 pb-2 w-full max-w-4xl mx-auto">
      <button
        v-for="suggestion in member.suggestions"
        :key="suggestion"
        type="button"
        class="px-2.5 py-1 text-xs rounded-full bg-n-blue-2 text-n-blue-11 hover:bg-n-blue-3 disabled:opacity-50"
        :disabled="isThinking"
        @click="send(suggestion)"
      >
        {{ suggestion }}
      </button>
    </div>
    <p
      v-if="notice"
      class="px-4 pb-2 text-xs text-n-ruby-11 w-full max-w-4xl mx-auto"
    >
      {{ notice }}
    </p>
    <div class="flex items-end gap-2 px-4 pb-4 w-full max-w-4xl mx-auto">
      <textarea
        ref="input"
        v-model="draft"
        rows="2"
        class="flex-1 px-3 py-2 text-sm border rounded-xl resize-none border-n-weak bg-n-solid-2 text-n-slate-12"
        :placeholder="
          t('VIRTUAL_CLINIC.CHAT.PLACEHOLDER', { name: member.name })
        "
        :disabled="isThinking"
        @keydown="onKeydown"
      />
      <Button
        v-if="isThinking"
        icon="i-lucide-square"
        ruby
        :label="t('VIRTUAL_CLINIC.CHAT.STOP')"
        :is-loading="stopping"
        data-stop
        @click="stop"
      />
      <Button
        v-else
        icon="i-lucide-send-horizontal"
        :disabled="!draft.trim()"
        @click="send(draft)"
      />
    </div>
  </section>
</template>
