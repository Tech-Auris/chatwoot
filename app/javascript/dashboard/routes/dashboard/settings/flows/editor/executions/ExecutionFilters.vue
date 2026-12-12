<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Popover from 'dashboard/components-next/popover/Popover.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import {
  EMPTY_FILTERS,
  EXECUTION_STATUSES,
  activeFilterCount,
  statusLabel,
} from './executionHelpers';

const filters = defineModel({ type: Object, required: true });

const { t } = useI18n();

const statusOptions = computed(() => [
  { value: '', label: t('FLOW_EDITOR.EXECUTIONS.FILTERS.ANY_STATUS') },
  ...Object.keys(EXECUTION_STATUSES).map(status => ({
    value: status,
    label: statusLabel(t, status),
  })),
]);

const count = computed(() => activeFilterCount(filters.value));

const update = (key, value) => {
  filters.value = { ...filters.value, [key]: value };
};

const clear = () => {
  filters.value = { ...EMPTY_FILTERS };
};
</script>

<template>
  <Popover align="start" disable-mobile-view>
    <span class="relative inline-flex">
      <Button
        ghost
        slate
        xs
        icon="i-lucide-funnel"
        data-test="execution-filters-button"
        :aria-label="t('FLOW_EDITOR.EXECUTIONS.FILTERS.BUTTON')"
      />
      <span
        v-if="count"
        data-test="execution-filters-count"
        class="absolute flex items-center justify-center px-1 rounded-full pointer-events-none -top-1 -end-1 min-w-4 h-4 text-xxs bg-n-brand text-white"
      >
        {{ count }}
      </span>
    </span>
    <template #content>
      <div class="flex flex-col gap-4 p-4 w-80" data-test="execution-filters">
        <div class="flex flex-col gap-1">
          <label class="text-xs font-medium text-n-slate-12">
            {{ t('FLOW_EDITOR.EXECUTIONS.FILTERS.STATUS') }}
          </label>
          <div class="[&>div]:w-full [&_select]:w-full">
            <Select
              :model-value="filters.status"
              :options="statusOptions"
              @update:model-value="value => update('status', value)"
            />
          </div>
        </div>
        <div class="flex flex-col gap-2">
          <span class="text-xs font-medium text-n-slate-12">
            {{ t('FLOW_EDITOR.EXECUTIONS.FILTERS.STARTED') }}
          </span>
          <Input
            :model-value="filters.startedFrom"
            type="datetime-local"
            size="sm"
            :label="t('FLOW_EDITOR.EXECUTIONS.FILTERS.EARLIEST')"
            :max="filters.startedTo"
            data-test="execution-filter-from"
            @update:model-value="value => update('startedFrom', value)"
          />
          <Input
            :model-value="filters.startedTo"
            type="datetime-local"
            size="sm"
            :label="t('FLOW_EDITOR.EXECUTIONS.FILTERS.LATEST')"
            :min="filters.startedFrom"
            data-test="execution-filter-to"
            @update:model-value="value => update('startedTo', value)"
          />
        </div>
        <Button
          link
          slate
          xs
          class="self-start"
          :label="t('FLOW_EDITOR.EXECUTIONS.FILTERS.CLEAR')"
          :disabled="!count"
          data-test="execution-filters-clear"
          @click="clear"
        />
      </div>
    </template>
  </Popover>
</template>
