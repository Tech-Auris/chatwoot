<script setup>
import { computed, onMounted, onBeforeUnmount, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { emitter } from 'shared/helpers/mitt';
import LockedButton from '../hub/LockedButton.vue';
import AgentsHub from '../hub/AgentsHub.vue';

// The right column of the Equipe screen: what the AI remembers, shown as a
// text file. With an AI teammate open, what that teammate uses (the clinic's,
// yours and its own); anywhere else, the clinic's. Each line is one memory.
// Reading is for every plan; editing is Padrão (padlock on Free).
const props = defineProps({
  // The teammate open in the middle column, null for a channel or a person.
  member: { type: Object, default: null },
  // The config of the page (`ai_team`), with `locks` (`memory_edit`).
  aiTeam: { type: Object, default: null },
});
const emit = defineEmits(['close']);
const locks = computed(() => props.aiTeam?.locks || {});

const { t, d } = useI18n();
const memories = ref([]);
const loaded = ref(false);

const load = async () => {
  try {
    const { data } = await VirtualClinicAPI.getMemories();
    memories.value = data.memories;
  } catch {
    memories.value = [];
  } finally {
    loaded.value = true;
  }
};

const key = computed(() => props.member?.persona || null);
const fileName = computed(() =>
  key.value
    ? `memoria-${props.member.name.toLowerCase().replace(/\s+/g, '-')}.md`
    : 'memoria-clinica.md'
);
const title = computed(() =>
  key.value
    ? t('VIRTUAL_CLINIC.TEAM.MEMORY.TITLE', { name: props.member.name })
    : t('VIRTUAL_CLINIC.TEAM.MEMORY.CLINIC_TITLE')
);

// Clinic memories for everyone (no agent), yours, then this teammate's own.
const sections = computed(() => {
  const all = memories.value;
  const clinic = all.filter(m => m.scope === 'clinic' && !m.agent_key);
  if (!key.value) return [{ key: 'CLINIC', items: clinic }];
  return [
    { key: 'CLINIC', items: clinic },
    {
      key: 'YOU',
      items: all.filter(
        m => m.scope === 'user' && (!m.agent_key || m.agent_key === key.value)
      ),
    },
    {
      key: 'AGENT',
      items: all.filter(m => m.scope === 'clinic' && m.agent_key === key.value),
    },
  ];
});
const empty = computed(() => sections.value.every(s => !s.items.length));
const updatedAt = computed(() =>
  Math.max(0, ...memories.value.map(m => m.updated_at || 0))
);

const hint = memory =>
  t(`VIRTUAL_CLINIC.TEAM.MEMORY.ORIGIN.${memory.origin.toUpperCase()}`, {
    date: d(new Date(memory.updated_at * 1000), 'short'),
  });

// Editing is the memory tab of Auris Agents, opened right here.
const editing = ref(false);
const edit = () => {
  editing.value = true;
};

// The answer may have saved something new ("lembrar").
const onAnswer = data => {
  if (data?.status === 'done') load();
};
onMounted(() => {
  load();
  emitter.on('virtualClinicMessageUpdated', onAnswer);
});
onBeforeUnmount(() => emitter.off('virtualClinicMessageUpdated', onAnswer));
watch(key, load);
</script>

<template>
  <aside
    class="flex flex-col h-full border-l w-80 shrink-0 border-n-weak bg-n-solid-2"
    data-test="memory-panel"
  >
    <header class="flex items-center gap-2 px-4 py-3 border-b border-n-weak">
      <Icon icon="i-lucide-brain" class="size-4 text-n-slate-11" />
      <h2 class="flex-1 text-sm font-semibold truncate text-n-slate-12">
        {{ title }}
      </h2>
      <Button
        icon="i-lucide-x"
        variant="ghost"
        color="slate"
        size="xs"
        :title="t('VIRTUAL_CLINIC.TEAM.MEMORY.CLOSE')"
        @click="emit('close')"
      />
    </header>
    <p
      class="flex items-center gap-1.5 px-4 py-2 text-xs border-b border-n-weak text-n-slate-11"
    >
      <Icon icon="i-lucide-file-text" class="size-3.5" />
      <span class="font-mono">{{ fileName }}</span>
      <span v-if="updatedAt">
        {{
          t('VIRTUAL_CLINIC.TEAM.MEMORY.UPDATED', {
            date: d(new Date(updatedAt * 1000), 'short'),
          })
        }}
      </span>
    </p>

    <div class="flex-1 px-4 py-3 overflow-y-auto">
      <p
        v-if="loaded && empty"
        class="py-8 text-sm text-center text-n-slate-11"
        data-test="memory-empty"
      >
        {{ t('VIRTUAL_CLINIC.TEAM.MEMORY.EMPTY') }}
      </p>
      <template v-else>
        <section
          v-for="section in sections"
          v-show="section.items.length"
          :key="section.key"
          class="mb-4"
        >
          <h3
            class="mb-2 text-xs font-semibold tracking-wider uppercase text-n-slate-11"
          >
            {{ t(`VIRTUAL_CLINIC.TEAM.MEMORY.SECTIONS.${section.key}`) }}
          </h3>
          <ul class="flex flex-col gap-2">
            <li
              v-for="memory in section.items"
              :key="memory.id"
              :title="hint(memory)"
              class="px-3 py-2 text-sm rounded-lg bg-n-alpha-1 text-n-slate-12"
            >
              {{ memory.text }}
              <span class="block mt-0.5 text-xs text-n-slate-11">
                {{ hint(memory) }}
              </span>
            </li>
          </ul>
        </section>
      </template>
      <p
        class="flex items-center justify-center gap-1 mt-2 text-xs text-n-slate-10"
      >
        <Icon icon="i-lucide-shield-check" class="size-3.5" />
        {{ t('VIRTUAL_CLINIC.TEAM.MEMORY.NO_PATIENT_DATA') }}
      </p>
    </div>

    <footer class="flex flex-col gap-2 px-4 py-3 border-t border-n-weak">
      <LockedButton
        feature="memory_edit"
        :locked="!!locks.memory_edit"
        :label="t('VIRTUAL_CLINIC.TEAM.MEMORY.EDIT')"
        icon="i-lucide-pencil"
        variant="outline"
        class="w-full"
        @click="edit"
      />
      <p v-if="locks.memory_edit" class="text-xs text-center text-n-slate-10">
        {{ t('VIRTUAL_CLINIC.TEAM.MEMORY.FREE_NOTE') }}
      </p>
    </footer>
    <AgentsHub
      v-if="editing && aiTeam"
      :ai-team="aiTeam"
      initial-tab="memory"
      @changed="load"
      @close="editing = false"
    />
  </aside>
</template>
