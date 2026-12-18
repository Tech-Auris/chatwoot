<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import { MAX_SPECIALTIES, sameName } from '../catalog';

// The professional's specialties (up to MAX_SPECIALTIES): search the account's list as you type,
// or create a new one ("Nova especialidade: “…”"), which waits for the Auris team's review.
const props = defineProps({
  id: { type: String, default: '' },
  // [{ name, pending_review }]
  options: { type: Array, required: true },
});
const emit = defineEmits(['create']);
const selected = defineModel({ type: Array, default: () => [] });
const { t } = useI18n();
const query = ref('');

const plain = value =>
  String(value)
    .normalize('NFD')
    .replace(/\p{Diacritic}/gu, '')
    .toLowerCase()
    .trim();

const isFull = computed(() => selected.value.length >= MAX_SPECIALTIES);
const isPending = name =>
  props.options.some(
    option => sameName(option.name, name) && option.pending_review
  );
const suggestions = computed(() => {
  const term = plain(query.value);
  if (!term) return [];
  return props.options
    .filter(option => plain(option.name).includes(term))
    .filter(option => !selected.value.some(name => sameName(name, option.name)))
    .slice(0, 8);
});
const canCreate = computed(
  () =>
    !!query.value.trim() &&
    !props.options.some(option => sameName(option.name, query.value))
);

const add = name => {
  if (isFull.value) return;
  selected.value = [...selected.value, name];
  query.value = '';
};
const create = () => {
  const name = query.value.trim();
  emit('create', name);
  add(name);
};
const remove = name => {
  selected.value = selected.value.filter(item => item !== name);
};
</script>

<template>
  <div class="flex flex-col gap-2">
    <div v-if="selected.length" class="flex flex-wrap gap-1.5">
      <span
        v-for="name in selected"
        :key="name"
        class="inline-flex items-center gap-1.5 py-1 ps-2.5 pe-1 text-xs font-medium rounded-full bg-n-alpha-2 text-n-slate-12"
      >
        {{ name }}
        <span
          v-if="isPending(name)"
          class="px-1.5 rounded-full bg-n-amber-3 text-n-amber-11 text-2xs"
        >
          {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.SPECIALTY_PENDING') }}
        </span>
        <button
          type="button"
          class="inline-flex items-center justify-center rounded-full size-4 hover:bg-n-alpha-3"
          :aria-label="
            t('GUIDED_SETUP.PROFESSIONALS_STEP.REMOVE_SPECIALTY', { name })
          "
          @click="remove(name)"
        >
          <span class="i-lucide-x size-3" />
        </button>
      </span>
    </div>
    <Input
      :id="props.id"
      v-model="query"
      :disabled="isFull"
      :placeholder="
        isFull
          ? t('GUIDED_SETUP.PROFESSIONALS_STEP.SPECIALTY_LIMIT', {
              count: MAX_SPECIALTIES,
            })
          : t('GUIDED_SETUP.PROFESSIONALS_STEP.SPECIALTY_PLACEHOLDER')
      "
      @enter="suggestions.length ? add(suggestions[0].name) : canCreate && create()"
    />
    <ul
      v-if="suggestions.length || canCreate"
      class="m-0 p-0 list-none flex flex-col p-1 border rounded-control border-n-weak bg-n-solid-2"
    >
      <li v-for="option in suggestions" :key="option.name">
        <button
          type="button"
          class="flex items-center justify-between w-full gap-2 px-2.5 py-1.5 text-sm text-left rounded-md text-n-slate-12 hover:bg-n-alpha-2"
          @click="add(option.name)"
        >
          {{ option.name }}
          <span
            v-if="option.pending_review"
            class="px-1.5 rounded-full bg-n-amber-3 text-n-amber-11 text-2xs"
          >
            {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.SPECIALTY_PENDING') }}
          </span>
        </button>
      </li>
      <li v-if="canCreate">
        <button
          type="button"
          class="flex items-center w-full gap-2 px-2.5 py-1.5 text-sm text-left rounded-md text-n-blue-11 hover:bg-n-alpha-2"
          @click="create"
        >
          <span class="i-lucide-plus size-3.5" />
          {{
            t('GUIDED_SETUP.PROFESSIONALS_STEP.SPECIALTY_NEW', {
              name: query.trim(),
            })
          }}
        </button>
      </li>
    </ul>
  </div>
</template>
