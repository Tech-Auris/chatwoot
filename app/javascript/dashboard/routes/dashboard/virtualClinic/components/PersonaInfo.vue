<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import { roleText, subtitleText } from '../teamStatus';

// The ⓘ of an AI teammate, opened as a modal: what it does, what it looks up
// (from its real tools, so it never gets out of date), why, what it doesn't
// see and what to ask it.
const props = defineProps({
  member: { type: Object, required: true },
  // The whole AI team, to name the teammates this one can ask.
  team: { type: Array, default: () => [] },
  chatEnabled: { type: Boolean, default: false },
  // Why the chat is off, for administrators and managers ('mcp', 'openai_key').
  chatMissing: { type: String, default: null },
});
// `ask` carries a sample question to leave in the chat field; `chat` opens it.
const emit = defineEmits(['ask', 'chat']);

const { t, te, tm, rt } = useI18n();

const dialog = ref(null);

const personaKey = computed(() => props.member.persona.toUpperCase());
const base = computed(() => `VIRTUAL_CLINIC.ABOUT.${personaKey.value}`);
// An agent the clinic created has no texts of its own: its scope and its
// suggestions say what it does and what to ask.
const isClinic = computed(() => props.member.origin === 'clinic');
const list = key => {
  if (isClinic.value) {
    return key === 'QUESTIONS' ? props.member.suggestions || [] : [];
  }
  return (tm(`${base.value}.${key}`) || []).map(item => rt(item));
};
const nameOf = persona =>
  props.team.find(member => member.persona === persona)?.name || '';

const access = computed(() => [
  ...new Set(
    (props.member.tools || []).map(tool => {
      const key = `VIRTUAL_CLINIC.TOOLS.${tool.toUpperCase()}`;
      return te(key) ? t(key) : tool;
    })
  ),
]);
const teammates = computed(() =>
  (props.member.delegates_to || []).map(nameOf).filter(Boolean)
);
const footer = computed(() => {
  if (props.chatEnabled) return t('VIRTUAL_CLINIC.ABOUT.FOOTER');
  const reason = (props.chatMissing || 'role').toUpperCase();
  return t(`VIRTUAL_CLINIC.ABOUT.FOOTER_OFF.${reason}`);
});

const close = () => dialog.value.close();
const ask = question => {
  close();
  emit('ask', question);
};
const chat = () => {
  close();
  emit('chat');
};
</script>

<template>
  <Button
    icon="i-lucide-info"
    variant="ghost"
    color="slate"
    size="xs"
    class="!w-5"
    :title="t('VIRTUAL_CLINIC.ABOUT.OPEN', { name: member.name })"
    @click="dialog.open()"
  />
  <Dialog
    ref="dialog"
    width="3xl"
    :show-cancel-button="false"
    :show-confirm-button="false"
  >
    <div class="flex flex-col gap-5 text-sm text-n-slate-12">
      <header class="flex items-start gap-3">
        <span
          class="grid text-lg font-semibold rounded-full size-12 shrink-0 place-items-center bg-n-teal-3 text-n-teal-11"
        >
          {{ member.name.charAt(0) }}
        </span>
        <div class="flex flex-col flex-1 min-w-0 gap-0.5">
          <h3 class="text-base font-semibold">
            {{ t('VIRTUAL_CLINIC.ABOUT.TITLE', { name: member.name }) }}
            <span class="ml-1 text-xs font-medium text-n-teal-11">
              {{ roleText(member, t) }}
            </span>
          </h3>
          <p data-summary class="text-n-slate-11">
            {{ subtitleText(member, t) }}
          </p>
        </div>
        <Button
          icon="i-lucide-x"
          variant="ghost"
          color="slate"
          size="sm"
          type="button"
          data-close
          :title="t('VIRTUAL_CLINIC.ABOUT.CLOSE')"
          @click="close"
        />
      </header>

      <div class="grid grid-cols-1 gap-x-6 gap-y-5 md:grid-cols-2">
        <section class="flex flex-col gap-1">
          <h4 class="text-xs font-medium text-n-slate-11">
            {{ t('VIRTUAL_CLINIC.ABOUT.DOES') }}
          </h4>
          <p>{{ isClinic ? member.scope : t(`${base}.DOES`) }}</p>
        </section>

        <section v-if="!isClinic" class="flex flex-col gap-1">
          <h4 class="text-xs font-medium text-n-slate-11">
            {{ t('VIRTUAL_CLINIC.ABOUT.WHY') }}
          </h4>
          <p>
            {{
              t(`${base}.WHY`, {
                manager: nameOf('manager'),
                marketing: nameOf('marketing'),
              })
            }}
          </p>
        </section>

        <section class="flex flex-col gap-1">
          <h4 class="text-xs font-medium text-n-slate-11">
            {{ t('VIRTUAL_CLINIC.ABOUT.ACCESS') }}
          </h4>
          <div class="flex flex-wrap gap-1">
            <span
              v-for="label in access"
              :key="label"
              data-access
              class="px-2 py-0.5 text-xs rounded-full bg-n-teal-3 text-n-teal-11"
            >
              {{ label }}
            </span>
          </div>
        </section>

        <section class="flex flex-col gap-1">
          <h4 class="text-xs font-medium text-n-slate-11">
            {{ t('VIRTUAL_CLINIC.ABOUT.NO_ACCESS') }}
          </h4>
          <div class="flex flex-wrap gap-1">
            <span
              v-for="label in list('NO_ACCESS')"
              :key="label"
              class="px-2 py-0.5 text-xs rounded-full bg-n-ruby-3 text-n-ruby-11"
            >
              {{ label }}
            </span>
          </div>
        </section>

        <section v-if="teammates.length" class="flex flex-col gap-1">
          <h4 class="text-xs font-medium text-n-slate-11">
            {{ t('VIRTUAL_CLINIC.ABOUT.CAN_ASK') }}
          </h4>
          <div class="flex flex-wrap gap-1">
            <span
              v-for="name in teammates"
              :key="name"
              data-teammate
              class="px-2 py-0.5 text-xs rounded-full bg-n-alpha-2 text-n-slate-12"
            >
              {{ name }}
            </span>
          </div>
        </section>

        <section class="flex flex-col gap-1">
          <h4 class="text-xs font-medium text-n-slate-11">
            {{ t('VIRTUAL_CLINIC.ABOUT.ASK') }}
          </h4>
          <template v-for="question in list('QUESTIONS')" :key="question">
            <button
              v-if="chatEnabled"
              type="button"
              data-question
              class="px-2.5 py-1 text-xs text-left rounded-lg bg-n-blue-2 text-n-blue-11 hover:bg-n-blue-3"
              @click="ask(question)"
            >
              {{ question }}
            </button>
            <p v-else data-question class="text-xs text-n-slate-11">
              {{ question }}
            </p>
          </template>
        </section>
      </div>
    </div>

    <template #footer>
      <div
        class="flex flex-col gap-3 pt-4 border-t shrink-0 border-n-weak md:flex-row md:items-center"
      >
        <p data-footer class="flex-1 text-xs text-n-slate-11">
          {{ footer }}
        </p>
        <Button
          v-if="chatEnabled"
          type="button"
          data-chat
          icon="i-lucide-message-circle"
          :label="t('VIRTUAL_CLINIC.ABOUT.CHAT', { name: member.name })"
          @click="chat"
        />
      </div>
    </template>
  </Dialog>
</template>
