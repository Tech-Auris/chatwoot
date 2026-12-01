<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Popover from 'dashboard/components-next/popover/Popover.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import Select from 'dashboard/components-next/select/Select.vue';

// The funnel next to the sort on the Fluxos screen (like n8n's): tags, status and the archived.
defineProps({
  tagOptions: { type: Array, required: true },
  statusOptions: { type: Array, required: true },
});

const tags = defineModel('tags', { type: Array, default: () => [] });
const status = defineModel('status', { type: String, default: '' });
const archived = defineModel('archived', { type: Boolean, default: false });

const { t } = useI18n();

const activeCount = computed(
  () => tags.value.length + (status.value ? 1 : 0) + (archived.value ? 1 : 0)
);

const toggleTag = (tag, checked) => {
  tags.value = checked
    ? [...tags.value, tag]
    : tags.value.filter(item => item !== tag);
};

const clear = () => {
  tags.value = [];
  status.value = '';
  archived.value = false;
};
</script>

<template>
  <Popover align="end">
    <Button
      size="sm"
      slate
      :faded="!activeCount"
      :solid="Boolean(activeCount)"
      icon="i-lucide-filter"
      :label="activeCount ? String(activeCount) : ''"
      :title="t('FLOWS.FILTERS.TITLE')"
    />
    <template #content>
      <div class="flex flex-col gap-4 p-4 w-72">
        <section class="flex flex-col gap-2">
          <h4 class="mb-0 text-sm font-medium text-n-slate-12">
            {{ t('FLOWS.FILTERS.TAGS') }}
          </h4>
          <p v-if="!tagOptions.length" class="mb-0 text-sm text-n-slate-11">
            {{ t('FLOWS.FILTERS.NO_TAGS') }}
          </p>
          <div v-else class="flex flex-col gap-2 overflow-y-auto max-h-48">
            <label
              v-for="tag in tagOptions"
              :key="tag"
              class="flex items-center gap-2 text-sm font-normal cursor-pointer text-n-slate-12"
            >
              <Checkbox
                :model-value="tags.includes(tag)"
                @update:model-value="toggleTag(tag, $event)"
              />
              <span class="truncate">{{ tag }}</span>
            </label>
          </div>
        </section>
        <section class="flex flex-col gap-2">
          <h4 class="mb-0 text-sm font-medium text-n-slate-12">
            {{ t('FLOWS.FILTERS.STATUS') }}
          </h4>
          <Select
            v-model="status"
            :options="statusOptions"
            class="!w-full [&>select]:w-full"
          />
          <label
            class="flex items-center gap-2 mt-1 text-sm font-normal cursor-pointer text-n-slate-12"
          >
            <Checkbox v-model="archived" />
            {{ t('FLOWS.FILTERS.SHOW_ARCHIVED') }}
          </label>
        </section>
        <Button
          v-if="activeCount"
          link
          slate
          sm
          class="self-start"
          :label="t('FLOWS.FILTERS.CLEAR')"
          @click="clear"
        />
      </div>
    </template>
  </Popover>
</template>
