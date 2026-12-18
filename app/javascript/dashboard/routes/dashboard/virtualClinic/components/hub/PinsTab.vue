<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';
import Button from 'dashboard/components-next/button/Button.vue';
import ChatChart from '../ChatChart.vue';
import LockedButton from './LockedButton.vue';

// The panel (T14, Padrão): the charts this person pinned from the chat. Each
// card asks its data again when it opens, so the numbers are today's.
const props = defineProps({
  aiTeam: { type: Object, required: true },
  locks: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const pins = ref([]);
const data = ref({});

const locked = computed(() => props.locks.pin_chart === true);
const nameOf = key =>
  props.aiTeam.members?.find(member => member.persona === key)?.name || key;

const refresh = async pin => {
  data.value[pin.id] = { loading: true };
  try {
    const response = await VirtualClinicAPI.getPinData(pin.id);
    data.value[pin.id] = response.data;
  } catch {
    data.value[pin.id] = { error: 'unavailable' };
  }
};

const load = async () => {
  if (locked.value) return;
  const response = await VirtualClinicAPI.getPins();
  pins.value = response.data.pins;
  pins.value.forEach(refresh);
};

const unpin = async pin => {
  await VirtualClinicAPI.unpin(pin.id);
  pins.value = pins.value.filter(item => item.id !== pin.id);
};

onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-3">
    <div class="flex items-start justify-between gap-3">
      <p class="text-sm text-n-slate-11">
        {{ t('VIRTUAL_CLINIC.PINS.ABOUT') }}
      </p>
      <LockedButton
        v-if="locked"
        locked
        feature="pin_chart"
        :label="t('VIRTUAL_CLINIC.PINS.UNLOCK')"
      />
    </div>
    <p v-if="!pins.length" class="text-sm text-n-slate-10" data-empty>
      {{ t('VIRTUAL_CLINIC.PINS.EMPTY') }}
    </p>
    <div class="grid gap-3 md:grid-cols-2">
      <div
        v-for="pin in pins"
        :key="pin.id"
        class="flex flex-col gap-1 p-3 border rounded-xl border-n-weak"
        data-pin-card
      >
        <div class="flex items-center justify-between gap-2">
          <p class="text-sm font-medium text-n-slate-12">{{ pin.title }}</p>
          <Button
            icon="i-lucide-x"
            variant="ghost"
            size="xs"
            :title="t('VIRTUAL_CLINIC.PINS.UNPIN')"
            data-unpin
            @click="unpin(pin)"
          />
        </div>
        <p class="text-xs text-n-slate-10">{{ nameOf(pin.agent_key) }}</p>
        <p v-if="data[pin.id]?.loading" class="text-xs text-n-slate-10">
          {{ t('VIRTUAL_CLINIC.PINS.LOADING') }}
        </p>
        <ChatChart v-else-if="data[pin.id]?.chart" :chart="data[pin.id].chart" />
        <p v-else-if="data[pin.id]?.error" class="text-xs text-n-ruby-11" data-pin-error>
          {{ t('VIRTUAL_CLINIC.PINS.UNAVAILABLE') }}
        </p>
      </div>
    </div>
  </div>
</template>
