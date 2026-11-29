<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Popover from 'dashboard/components-next/popover/Popover.vue';

// The ⓘ of an AI teammate: what it does, what it looks up (from its real
// tools, so it never gets out of date), why, what it doesn't see and what to
// ask it.
const props = defineProps({
  member: { type: Object, required: true },
  // The whole AI team, to name the teammates this one can ask.
  team: { type: Array, default: () => [] },
  chatEnabled: { type: Boolean, default: false },
  // Why the chat is off, for administrators and managers ('mcp', 'openai_key').
  chatMissing: { type: String, default: null },
});
const emit = defineEmits(['ask']);

const { t, te, tm, rt } = useI18n();

const base = computed(
  () => `VIRTUAL_CLINIC.ABOUT.${props.member.persona.toUpperCase()}`
);
const list = key => (tm(`${base.value}.${key}`) || []).map(item => rt(item));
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
  (props.member.delegates_to || []).map(nameOf).filter(Boolean).join(', ')
);
const footer = computed(() => {
  if (props.chatEnabled) return t('VIRTUAL_CLINIC.ABOUT.FOOTER');
  const reason = (props.chatMissing || 'role').toUpperCase();
  return t(`VIRTUAL_CLINIC.ABOUT.FOOTER_OFF.${reason}`);
});

const ask = (question, hide) => {
  hide();
  emit('ask', question);
};
</script>

<template>
  <Popover align="start">
    <Button
      icon="i-lucide-info"
      variant="ghost"
      color="slate"
      size="xs"
      class="!w-5"
      :title="t('VIRTUAL_CLINIC.ABOUT.OPEN', { name: member.name })"
    />
    <template #content="{ hide }">
      <div class="flex flex-col gap-3 p-4 text-sm w-80 text-n-slate-12">
        <h3 class="font-semibold">
          {{ t('VIRTUAL_CLINIC.ABOUT.TITLE', { name: member.name }) }}
          <span class="ml-1 text-xs font-medium text-n-teal-11">
            {{ t(`VIRTUAL_CLINIC.PERSONAS.${member.persona.toUpperCase()}`) }}
          </span>
        </h3>

        <section class="flex flex-col gap-1">
          <h4 class="text-xs font-medium text-n-slate-11">
            {{ t('VIRTUAL_CLINIC.ABOUT.DOES') }}
          </h4>
          <p>{{ t(`${base}.DOES`) }}</p>
          <p v-if="teammates" class="text-xs text-n-slate-11">
            {{ t('VIRTUAL_CLINIC.ABOUT.CAN_ASK', { names: teammates }) }}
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
              @click="ask(question, hide)"
            >
              {{ question }}
            </button>
            <p v-else data-question class="text-xs text-n-slate-11">
              {{ question }}
            </p>
          </template>
        </section>

        <p
          data-footer
          class="pt-2 text-xs border-t border-n-weak text-n-slate-11"
        >
          {{ footer }}
        </p>
      </div>
    </template>
  </Popover>
</template>
