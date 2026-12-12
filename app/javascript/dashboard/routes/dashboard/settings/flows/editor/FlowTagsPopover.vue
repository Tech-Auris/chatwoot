<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Popover from 'dashboard/components-next/popover/Popover.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import Input from 'dashboard/components-next/input/Input.vue';

// The flow's tags next to its name in the editor (like n8n's): pick from the
// tags other flows use or type a new one.
const props = defineProps({
  suggestions: { type: Array, default: () => [] },
  disabled: { type: Boolean, default: false },
});

const tags = defineModel({ type: Array, default: () => [] });

const { t } = useI18n();
const query = ref('');

const options = computed(() => {
  const term = query.value.trim().toLowerCase();
  const all = [...new Set([...tags.value, ...props.suggestions])].sort(
    (a, b) => a.localeCompare(b)
  );
  return term ? all.filter(tag => tag.toLowerCase().includes(term)) : all;
});

const canCreate = computed(() => {
  const name = query.value.trim();
  return Boolean(name) && !options.value.some(tag => tag === name);
});

const toggle = (tag, checked) => {
  tags.value = checked
    ? [...tags.value, tag]
    : tags.value.filter(item => item !== tag);
};

const create = () => {
  const name = query.value.trim();
  if (!name) return;
  if (!tags.value.includes(name)) tags.value = [...tags.value, name];
  query.value = '';
};
</script>

<template>
  <div class="flex items-center min-w-0 gap-1">
    <span
      v-for="tag in tags"
      :key="tag"
      class="px-1.5 text-xs border rounded-md border-n-weak bg-n-alpha-1 text-n-slate-11 truncate max-w-32"
    >
      {{ tag }}
    </span>
    <Popover v-if="!disabled" align="start">
      <Button
        ghost
        slate
        xs
        :icon="tags.length ? 'i-lucide-pencil' : 'i-lucide-tag'"
        :label="tags.length ? '' : t('FLOW_EDITOR.TAGS.ADD')"
        :title="t('FLOW_EDITOR.TAGS.EDIT')"
      />
      <template #content>
        <div class="flex flex-col gap-3 p-3 w-64">
          <Input
            v-model="query"
            size="sm"
            :placeholder="t('FLOW_EDITOR.TAGS.SEARCH')"
            @enter="create"
          />
          <div class="flex flex-col gap-2 overflow-y-auto max-h-52">
            <label
              v-for="tag in options"
              :key="tag"
              class="flex items-center gap-2 text-sm font-normal cursor-pointer text-n-slate-12"
            >
              <Checkbox
                :model-value="tags.includes(tag)"
                @update:model-value="toggle(tag, $event)"
              />
              <span class="truncate">{{ tag }}</span>
            </label>
            <p
              v-if="!options.length && !canCreate"
              class="mb-0 text-sm text-n-slate-11"
            >
              {{ t('FLOW_EDITOR.TAGS.EMPTY') }}
            </p>
          </div>
          <Button
            v-if="canCreate"
            faded
            slate
            sm
            icon="i-lucide-plus"
            :label="t('FLOW_EDITOR.TAGS.CREATE', { tag: query.trim() })"
            @click="create"
          />
        </div>
      </template>
    </Popover>
  </div>
</template>
