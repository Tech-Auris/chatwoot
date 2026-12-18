<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import PendingActionCard from '../PendingActionCard.vue';
import LockedButton from './LockedButton.vue';

// "Aguardando aprovação" (T10, Padrão): every write the AI team asked this
// person for, from the chat, routines and tasks.
const props = defineProps({
  aiTeam: { type: Object, required: true },
  locks: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const actions = ref([]);

const locked = computed(() => props.locks.write_actions === true);
const nameOf = key =>
  props.aiTeam.members?.find(member => member.persona === key)?.name || key;

const load = async () => {
  if (locked.value) return;
  const { data } = await VirtualClinicAPI.getPendingActions();
  actions.value = data.pending_actions;
};

const decided = (action, data) => Object.assign(action, data);

onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-3">
    <div class="flex items-start justify-between gap-3">
      <p class="text-sm text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.HUB.APPROVALS.ABOUT') }}
      </p>
      <LockedButton
        v-if="locked"
        :locked="locked"
        :label="t('VIRTUAL_CLINIC.HUB.APPROVALS.UNLOCK')"
        feature="write_actions"
      />
    </div>
    <p v-if="!actions.length" class="text-sm text-n-slate-10" data-empty>
      {{ t('VIRTUAL_CLINIC.HUB.APPROVALS.EMPTY') }}
    </p>
    <PendingActionCard
      v-for="action in actions"
      :key="action.id"
      :action="action"
      :agent-name="nameOf(action.agent_key)"
      @decided="data => decided(action, data)"
    />
  </div>
</template>
