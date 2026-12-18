<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import AgentsTab from './AgentsTab.vue';
import SkillsTab from './SkillsTab.vue';
import MemoryTab from './MemoryTab.vue';
import RoutinesTab from './RoutinesTab.vue';
import TasksTab from './TasksTab.vue';
import ApprovalsTab from './ApprovalsTab.vue';
import PinsTab from './PinsTab.vue';
import RoomsTab from './RoomsTab.vue';

// Auris Agents: what the AI team knows, remembers and does on its own. Each
// tab says on its own what the Free plan gets (padlocks, never hidden).
const props = defineProps({
  // The config of the page (`ai_team`), with `plan` and `locks`.
  aiTeam: { type: Object, required: true },
  initialTab: { type: String, default: 'agents' },
});
const emit = defineEmits(['close', 'changed']);

const { t } = useI18n();
const dialog = ref(null);
const tab = ref(props.initialTab);

const TABS = {
  agents: AgentsTab,
  skills: SkillsTab,
  memory: MemoryTab,
  routines: RoutinesTab,
  tasks: TasksTab,
  approvals: ApprovalsTab,
  pins: PinsTab,
  rooms: RoomsTab,
};
const tabs = computed(() => Object.keys(TABS));
const locks = computed(() => props.aiTeam.locks || {});

onMounted(() => dialog.value.open());
</script>

<template>
  <Dialog
    ref="dialog"
    width="5xl"
    overflow-y-auto
    :title="t('VIRTUAL_CLINIC.HUB.TITLE')"
    :description="
      t(`VIRTUAL_CLINIC.HUB.PLAN_NAME.${(aiTeam.plan || 'free').toUpperCase()}`)
    "
    :show-confirm-button="false"
    :cancel-button-label="t('VIRTUAL_CLINIC.HUB.CLOSE')"
    @close="emit('close')"
  >
    <nav class="flex flex-wrap gap-1 pb-3 border-b border-n-weak">
      <button
        v-for="key in tabs"
        :key="key"
        type="button"
        class="px-3 py-1.5 text-sm rounded-lg"
        :class="
          tab === key
            ? 'bg-n-alpha-2 text-n-slate-12 font-medium'
            : 'text-n-slate-11 hover:bg-n-alpha-1'
        "
        :data-tab="key"
        @click="tab = key"
      >
        {{ t(`VIRTUAL_CLINIC.HUB.TABS.${key.toUpperCase()}`) }}
      </button>
    </nav>
    <component
      :is="TABS[tab]"
      class="pt-3"
      :ai-team="aiTeam"
      :locks="locks"
      @changed="emit('changed')"
    />
  </Dialog>
</template>
