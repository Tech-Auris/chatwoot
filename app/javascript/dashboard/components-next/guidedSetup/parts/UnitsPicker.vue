<script setup>
import { useI18n } from 'vue-i18n';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import { toggle } from '../catalog';

// "Unidades que …": a checkbox per saved unit plus "Marcar todas" / "Desmarcar todas". The parent
// hides it when the clinic has a single unit (that one comes marked).
defineProps({
  units: { type: Array, required: true },
  label: { type: String, required: true },
  error: { type: String, default: '' },
});
const ids = defineModel({ type: Array, default: () => [] });
const { t } = useI18n();

const toggleAll = units => {
  ids.value =
    ids.value.length === units.length ? [] : units.map(unit => unit.id);
};
</script>

<template>
  <div class="flex flex-col gap-2">
    <div class="flex items-center justify-between gap-2">
      <span class="text-heading-3 text-n-slate-12">{{ label }}</span>
      <button
        type="button"
        class="text-xs font-medium text-n-blue-11 hover:underline"
        @click="toggleAll(units)"
      >
        {{
          ids.length === units.length
            ? t('GUIDED_SETUP.CATALOG.UNSELECT_ALL')
            : t('GUIDED_SETUP.CATALOG.SELECT_ALL')
        }}
      </button>
    </div>
    <div class="grid gap-2 sm:grid-cols-2">
      <label
        v-for="unit in units"
        :key="unit.id"
        class="flex items-center gap-2 px-3 py-2 text-sm border cursor-pointer rounded-control border-n-weak text-n-slate-12"
      >
        <Checkbox
          :model-value="ids.includes(unit.id)"
          @update:model-value="ids = toggle(ids, unit.id)"
        />
        <span class="truncate">{{ unit.name }}</span>
      </label>
    </div>
    <p v-if="error" class="mb-0 text-xs text-n-ruby-11">{{ error }}</p>
  </div>
</template>
