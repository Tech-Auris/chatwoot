<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';

// Light table pagination (Dashboard recipe). Hidden when everything fits in one page.
// PaginationFooter.vue stays for the full-page list footers.
const props = defineProps({
  totalItems: { type: Number, required: true },
  itemsPerPage: { type: Number, default: 50 },
});

const page = defineModel('page', { type: Number, default: 1 });

const { t } = useI18n();

const totalPages = computed(() =>
  Math.max(1, Math.ceil(props.totalItems / props.itemsPerPage))
);
const firstItem = computed(() => (page.value - 1) * props.itemsPerPage + 1);
const lastItem = computed(() =>
  Math.min(page.value * props.itemsPerPage, props.totalItems)
);
</script>

<template>
  <div>
    <nav
      v-if="totalPages > 1"
      :aria-label="t('LIST_PAGINATION.ARIA_LABEL')"
      class="flex flex-wrap items-center justify-between gap-2 pt-3 text-xs text-n-slate-11"
    >
      <span class="tabular-nums">
        {{
          t('LIST_PAGINATION.RANGE', {
            first: firstItem,
            last: lastItem,
            total: totalItems,
          })
        }}
      </span>
      <div class="flex items-center gap-2">
        <Button
          type="button"
          variant="outline"
          size="sm"
          icon="i-lucide-chevron-left"
          :label="t('LIST_PAGINATION.PREVIOUS')"
          :disabled="page <= 1"
          @click="page -= 1"
        />
        <span class="tabular-nums" aria-live="polite">
          {{ t('LIST_PAGINATION.PAGE', { page, total: totalPages }) }}
        </span>
        <Button
          type="button"
          variant="outline"
          size="sm"
          icon="i-lucide-chevron-right"
          trailing-icon
          :label="t('LIST_PAGINATION.NEXT')"
          :disabled="page >= totalPages"
          @click="page += 1"
        />
      </div>
    </nav>
  </div>
</template>
