<script setup>
// The editor's AI assistant (account's own OpenAI key): explains the flow and its executions,
// and drafts a whole flow the user can apply to the rascunho. The answer comes through
// ActionCable (`flow_assistant.reply`), matched by request_id; the chat stays in this panel.
import { ref, computed, nextTick } from 'vue';
import { useI18n } from 'vue-i18n';
import { useEmitter } from 'dashboard/composables/emitter';
import { useAccount } from 'dashboard/composables/useAccount';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import FlowsAPI from 'dashboard/api/flows';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  flowId: { type: Number, required: true },
  graph: { type: Object, required: true },
  trigger: { type: Object, default: () => ({}) },
  available: { type: Boolean, default: false },
});

const emit = defineEmits(['apply', 'close']);

const TIMEOUT = 120000;
const SUGGESTIONS = ['EXPLAIN', 'LAST_RUN', 'CREATE'];

const { t } = useI18n();
const { accountScopedRoute } = useAccount();

const messages = ref([]);
const draft = ref('');
const pendingId = ref(null);
const listRef = ref(null);
let timer = null;

const busy = computed(() => Boolean(pendingId.value));
const integrationRoute = computed(() =>
  accountScopedRoute('settings_applications_integration', {
    integration_id: 'openai',
  })
);

const scrollDown = async () => {
  await nextTick();
  if (listRef.value) listRef.value.scrollTop = listRef.value.scrollHeight;
};

const finish = entry => {
  clearTimeout(timer);
  pendingId.value = null;
  messages.value.push({ role: 'assistant', ...entry });
  scrollDown();
};

const send = async text => {
  const content = (text ?? draft.value).trim();
  if (!content || busy.value) return;
  messages.value.push({ role: 'user', content });
  draft.value = '';
  const requestId = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  pendingId.value = requestId;
  scrollDown();
  timer = setTimeout(() => {
    if (pendingId.value === requestId) {
      finish({ content: t('FLOW_EDITOR.ASSISTANT.ERRORS.failed') });
    }
  }, TIMEOUT);
  try {
    await FlowsAPI.assistant(props.flowId, {
      request_id: requestId,
      messages: messages.value
        .filter(message => message.content)
        .map(({ role, content: body }) => ({ role, content: body })),
      draft_graph: props.graph,
      trigger: props.trigger,
    });
  } catch (error) {
    finish({
      content:
        error?.response?.data?.error ||
        t('FLOW_EDITOR.ASSISTANT.ERRORS.failed'),
    });
  }
};

useEmitter(BUS_EVENTS.FLOW_ASSISTANT_REPLY, data => {
  if (data.request_id !== pendingId.value) return;
  if (data.error) {
    finish({ content: t(`FLOW_EDITOR.ASSISTANT.ERRORS.${data.error}`) });
    return;
  }
  finish({
    content: data.reply,
    proposal: data.graph ? { graph: data.graph, trigger: data.trigger } : null,
    issues: data.issues || [],
    applied: false,
  });
});

const proposalSummary = message =>
  t('FLOW_EDITOR.ASSISTANT.PROPOSAL', {
    count: message.proposal.graph.nodes.filter(
      node => !['start', 'settings'].includes(node.type)
    ).length,
  });

const apply = message => {
  emit('apply', message.proposal);
  message.applied = true;
};

const onKeydown = event => {
  if (event.key === 'Enter' && !event.shiftKey) {
    event.preventDefault();
    send();
  }
};
</script>

<template>
  <aside
    class="flex flex-col min-h-0 border-s w-96 border-n-weak bg-n-solid-1 shrink-0"
    data-test="flow-assistant"
    @keydown.esc="emit('close')"
  >
    <div class="flex items-center gap-2 p-3 border-b border-n-weak shrink-0">
      <span class="i-lucide-sparkles size-4 text-n-iris-10" />
      <span class="flex-1 text-sm font-medium text-n-slate-12">
        {{ t('FLOW_EDITOR.ASSISTANT.TITLE') }}
      </span>
      <Button
        ghost
        slate
        xs
        icon="i-lucide-x"
        :title="t('FLOW_EDITOR.PALETTE.CLOSE')"
        @click="emit('close')"
      />
    </div>

    <div
      v-if="!available"
      class="flex flex-col items-start gap-3 p-4 text-sm text-n-slate-11"
      data-test="assistant-setup"
    >
      <p>{{ t('FLOW_EDITOR.ASSISTANT.SETUP') }}</p>
      <router-link :to="integrationRoute" class="text-n-brand hover:underline">
        {{ t('FLOW_EDITOR.ASSISTANT.SETUP_LINK') }}
      </router-link>
    </div>

    <template v-else>
      <div
        ref="listRef"
        class="flex flex-col flex-1 min-h-0 gap-3 p-3 overflow-y-auto"
      >
        <div
          v-if="!messages.length"
          class="flex flex-col gap-2 text-sm text-n-slate-11"
        >
          <p>{{ t('FLOW_EDITOR.ASSISTANT.INTRO') }}</p>
          <button
            v-for="key in SUGGESTIONS"
            :key="key"
            type="button"
            class="!px-3 !py-2 text-start !rounded-lg bg-n-alpha-2 hover:bg-n-alpha-3 text-n-slate-12"
            @click="send(t(`FLOW_EDITOR.ASSISTANT.SUGGESTIONS.${key}`))"
          >
            {{ t(`FLOW_EDITOR.ASSISTANT.SUGGESTIONS.${key}`) }}
          </button>
        </div>
        <div
          v-for="(message, index) in messages"
          :key="index"
          class="flex flex-col gap-2"
          :class="message.role === 'user' ? 'items-end' : 'items-start'"
        >
          <p
            class="max-w-[85%] px-3 py-2 text-sm rounded-xl whitespace-pre-line"
            :class="
              message.role === 'user'
                ? 'bg-n-brand text-white'
                : 'bg-n-alpha-2 text-n-slate-12'
            "
          >
            {{ message.content }}
          </p>
          <div
            v-if="message.proposal"
            class="flex flex-col gap-2 p-3 text-sm border rounded-xl border-n-weak w-[85%]"
            data-test="assistant-proposal"
          >
            <span class="font-medium text-n-slate-12">
              {{ proposalSummary(message) }}
            </span>
            <span v-if="message.issues.length" class="text-xs text-n-amber-11">
              {{
                t('FLOW_EDITOR.ASSISTANT.ISSUES', {
                  count: message.issues.length,
                })
              }}
            </span>
            <Button
              sm
              :label="
                message.applied
                  ? t('FLOW_EDITOR.ASSISTANT.APPLIED')
                  : t('FLOW_EDITOR.ASSISTANT.APPLY')
              "
              :disabled="message.applied"
              @click="apply(message)"
            />
            <span class="text-xs text-n-slate-10">
              {{ t('FLOW_EDITOR.ASSISTANT.APPLY_HINT') }}
            </span>
          </div>
        </div>
        <p v-if="busy" class="text-sm text-n-slate-10 animate-pulse">
          {{ t('FLOW_EDITOR.ASSISTANT.THINKING') }}
        </p>
      </div>
      <div
        class="flex items-end gap-2 p-3 border-t border-n-weak shrink-0"
        data-test="flow-assistant-composer"
      >
        <textarea
          v-model="draft"
          rows="2"
          class="flex-1 !mb-0 text-sm resize-none"
          :placeholder="t('FLOW_EDITOR.ASSISTANT.PLACEHOLDER')"
          @keydown="onKeydown"
        />
        <Button
          sm
          icon="i-lucide-send-horizontal"
          :title="t('FLOW_EDITOR.ASSISTANT.SEND')"
          :disabled="busy || !draft.trim()"
          @click="send()"
        />
      </div>
    </template>
  </aside>
</template>
