<script setup>
import { useI18n } from 'vue-i18n';

// The list of blocks 3–5 (the Dashboard's TabelaDeCadastro): a count strip, one row per item
// (click opens it, the bin removes it) and the "+ Cadastrar …" row at the end.
//   columns: [{ label, icon, class }]                  the first one is the item's name
//   rows:    [{ key, name, detail, cells: [{ text, badge, muted }], fixed }]
defineProps({
  columns: { type: Array, required: true },
  rows: { type: Array, required: true },
  count: { type: String, default: '' },
  note: { type: String, default: '' },
  newLabel: { type: String, required: true },
});
const emit = defineEmits(['open', 'remove', 'new']);
const { t } = useI18n();
</script>

<template>
  <div class="flex flex-col gap-3">
    <div
      v-if="count || note"
      class="flex items-center justify-between gap-3 px-4 py-3 border rounded-card border-n-weak bg-n-solid-1"
    >
      <p class="mb-0 text-sm font-semibold tabular-nums text-n-slate-12">
        {{ count }}
      </p>
      <p v-if="note" class="mb-0 text-xs text-right text-n-slate-11">
        {{ note }}
      </p>
    </div>
    <div class="overflow-x-auto border rounded-card border-n-weak bg-n-solid-1">
      <table class="w-full text-sm table-fixed">
        <thead>
          <tr class="border-b border-n-weak">
            <th
              v-for="column in columns"
              :key="column.label"
              class="px-3 py-2.5 text-xs font-medium text-left uppercase text-n-slate-11"
              :class="column.class"
            >
              <span class="flex items-center gap-1.5">
                <span
                  v-if="column.icon"
                  class="size-3.5"
                  :class="column.icon"
                />
                {{ column.label }}
              </span>
            </th>
            <th class="w-12">
              <span class="sr-only">{{
                t('GUIDED_SETUP.CATALOG.ACTIONS')
              }}</span>
            </th>
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="row in rows"
            :key="row.key"
            class="border-b border-n-weak"
            :class="{ 'cursor-pointer hover:bg-n-alpha-1': !row.fixed }"
            @click="!row.fixed && emit('open', row.key)"
          >
            <td class="p-1.5 align-middle">
              <button
                type="button"
                :disabled="row.fixed"
                :aria-label="
                  row.fixed
                    ? row.name
                    : t('GUIDED_SETUP.CATALOG.OPEN', { name: row.name })
                "
                class="flex items-center w-full gap-3 px-2 py-1.5 text-left rounded-control disabled:cursor-default"
                @click.stop="emit('open', row.key)"
              >
                <span
                  class="flex items-center justify-center size-8 shrink-0 rounded-control"
                  :class="
                    row.fixed
                      ? 'bg-n-alpha-2 text-n-slate-11'
                      : row.incomplete
                        ? 'bg-n-warning/10 text-n-warning'
                        : 'bg-n-success/10 text-n-success'
                  "
                >
                  <span
                    class="size-4"
                    :class="
                      row.incomplete
                        ? 'i-lucide-alert-triangle'
                        : 'i-lucide-check'
                    "
                  />
                </span>
                <span class="min-w-0">
                  <span
                    class="block text-sm font-medium truncate text-n-slate-12"
                  >
                    {{ row.name }}
                  </span>
                  <span
                    v-if="row.detail"
                    class="block text-xs truncate text-n-slate-11"
                  >
                    {{ row.detail }}
                  </span>
                </span>
              </button>
            </td>
            <td
              v-for="(cell, index) in row.cells"
              :key="index"
              class="px-3 py-1.5 truncate align-middle"
            >
              <span
                v-if="cell.badge"
                class="inline-flex px-2 py-0.5 text-xs font-medium rounded-md tabular-nums bg-n-alpha-2 text-n-slate-12"
              >
                {{ cell.text }}
              </span>
              <span
                v-else
                :class="cell.muted ? 'text-xs text-n-slate-11' : 'tabular-nums'"
              >
                {{ cell.text }}
              </span>
            </td>
            <td class="w-12 p-1.5 text-right align-middle">
              <button
                v-if="!row.fixed"
                type="button"
                class="inline-flex items-center justify-center rounded-md size-8 text-n-slate-11 hover:text-n-ruby-11 hover:bg-n-alpha-2"
                :aria-label="
                  t('GUIDED_SETUP.CATALOG.REMOVE', { name: row.name })
                "
                @click.stop="emit('remove', row.key)"
              >
                <span class="i-lucide-trash-2 size-4" />
              </button>
            </td>
          </tr>
          <tr>
            <td :colspan="columns.length + 1" class="p-1.5">
              <button
                type="button"
                class="flex items-center w-full gap-3 px-2 py-1.5 text-left transition-colors rounded-control text-n-blue-11 hover:bg-n-alpha-1"
                @click="emit('new')"
              >
                <span
                  class="flex items-center justify-center size-8 shrink-0 rounded-control bg-n-blue-2 text-n-blue-11"
                >
                  <span class="i-lucide-plus size-4" />
                </span>
                <span class="text-sm font-medium">{{ newLabel }}</span>
              </button>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>
