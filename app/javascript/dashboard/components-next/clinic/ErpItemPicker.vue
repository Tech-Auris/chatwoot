<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { debounce } from '@chatwoot/utils';
import ErpCatalogAPI from 'dashboard/api/erpCatalog';
import { useErpCatalog } from 'dashboard/composables/useErpCatalog';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';

// "Item no <ERP>": links a clinic record to an item of the same category in the clinic's ERP,
// picked by name. The code is what the AI books with; the name is shown and saved by the server.
// A saved code the ERP doesn't have shows as "not found"; when the ERP is out the saved name
// stays and the search is off. The Auris team may also type a code (ERP without a list).
const props = defineProps({
  category: { type: String, required: true },
  // Plans are searched inside their insurer, by the insurer's code.
  insurerCode: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
  showLabel: { type: Boolean, default: true },
});

const code = defineModel('code', { type: String, default: '' });
const name = defineModel('name', { type: String, default: '' });

const { t } = useI18n();
const { erpName, canList, isSuperAdmin } = useErpCatalog();

const query = ref('');
const results = ref(null);
const isSearching = ref(false);
// found | missing | unavailable, for the saved code.
const status = ref('');

const listable = computed(() => canList(props.category));
const canSearch = computed(
  () => listable.value && !props.disabled && status.value !== 'unavailable'
);
const linkedName = computed(() => name.value || code.value);

const resolve = async () => {
  if (!code.value || !listable.value) return;
  try {
    const { data } = await ErpCatalogAPI.resolve(
      props.category,
      [code.value],
      props.insurerCode
    );
    const found = data.payload[code.value];
    status.value = found ? 'found' : 'missing';
    if (found) name.value = found;
  } catch {
    status.value = 'unavailable';
  }
};

const search = async (refresh = false) => {
  if (query.value.trim().length < 2) {
    results.value = null;
    return;
  }
  isSearching.value = true;
  try {
    const { data } = await ErpCatalogAPI.search(props.category, {
      q: query.value.trim(),
      insurerCode: props.insurerCode,
      refresh,
    });
    results.value = data.payload;
  } catch {
    status.value = 'unavailable';
    results.value = null;
  } finally {
    isSearching.value = false;
  }
};
const debouncedSearch = debounce(() => search(), 300);

const pick = item => {
  code.value = item.code;
  name.value = item.name;
  status.value = 'found';
  query.value = '';
  results.value = null;
};

const unlink = () => {
  code.value = '';
  name.value = '';
  status.value = '';
};

onMounted(resolve);
</script>

<template>
  <div class="flex flex-col min-w-0 gap-1">
    <span v-if="showLabel" class="text-sm font-medium text-n-slate-12">
      {{ t('CLINIC_SETTINGS.ERP_LINK.LABEL', { erp: erpName }) }}
    </span>
    <div
      v-if="code"
      class="flex flex-wrap items-center justify-between gap-2 px-3 py-2 rounded-lg outline outline-1"
      :class="status === 'missing' ? 'outline-n-ruby-8' : 'outline-n-weak'"
    >
      <span class="flex flex-col min-w-0">
        <span class="text-sm truncate text-n-slate-12">{{ linkedName }}</span>
        <span
          class="text-xs"
          :class="status === 'missing' ? 'text-n-ruby-11' : 'text-n-slate-11'"
        >
          {{
            status === 'missing'
              ? t('CLINIC_SETTINGS.ERP_LINK.NOT_FOUND', { erp: erpName })
              : t('CLINIC_SETTINGS.ERP_LINK.CODE', { code })
          }}
        </span>
      </span>
      <Button
        v-if="!disabled && (listable || isSuperAdmin)"
        :label="t('CLINIC_SETTINGS.ERP_LINK.UNLINK')"
        variant="ghost"
        color="slate"
        size="xs"
        @click="unlink"
      />
    </div>
    <span v-else-if="disabled || !canSearch" class="text-sm text-n-slate-11">
      {{ t('CLINIC_SETTINGS.ERP_LINK.NOT_LINKED') }}
    </span>
    <p v-if="status === 'unavailable'" class="text-xs text-n-amber-11">
      {{ t('CLINIC_SETTINGS.ERP_LINK.UNAVAILABLE', { erp: erpName }) }}
    </p>
    <p
      v-if="!listable && !isSuperAdmin && !disabled"
      class="text-xs text-n-slate-11"
    >
      {{ t('CLINIC_SETTINGS.ERP_LINK.TEAM_ONLY') }}
    </p>
    <div v-if="canSearch" class="flex flex-col gap-1">
      <div class="flex items-center gap-2">
        <Input
          v-model="query"
          class="flex-1"
          :placeholder="t('CLINIC_SETTINGS.ERP_LINK.SEARCH', { erp: erpName })"
          @input="debouncedSearch"
        />
        <Button
          v-tooltip="t('CLINIC_SETTINGS.ERP_LINK.REFRESH')"
          icon="i-lucide-refresh-cw"
          variant="ghost"
          color="slate"
          size="sm"
          :is-loading="isSearching"
          @click="search(true)"
        />
      </div>
      <span
        v-if="query && query.trim().length < 2"
        class="text-xs text-n-slate-11"
      >
        {{ t('CLINIC_SETTINGS.ERP_LINK.SEARCH_HINT') }}
      </span>
      <div
        v-else-if="results"
        class="flex flex-col py-1 overflow-auto rounded-lg max-h-60 outline outline-1 outline-n-weak"
      >
        <button
          v-for="item in results"
          :key="item.code"
          type="button"
          class="flex items-center justify-between gap-3 px-3 py-1.5 text-sm text-left hover:bg-n-alpha-1 text-n-slate-12"
          @click="pick(item)"
        >
          <span class="truncate">{{ item.name }}</span>
          <span class="text-xs text-n-slate-11">{{ item.code }}</span>
        </button>
        <span
          v-if="!results.length"
          class="px-3 py-1.5 text-xs text-n-slate-11"
        >
          {{ t('CLINIC_SETTINGS.ERP_LINK.NO_RESULTS') }}
        </span>
      </div>
    </div>
    <Input
      v-if="isSuperAdmin && !disabled"
      v-model="code"
      :placeholder="t('CLINIC_SETTINGS.ERP_LINK.MANUAL')"
      @input="name = ''"
    />
  </div>
</template>
