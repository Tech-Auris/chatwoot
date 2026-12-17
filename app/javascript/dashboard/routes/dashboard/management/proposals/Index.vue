<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { format, parseISO } from 'date-fns';
import { debounce } from '@chatwoot/utils';
import { useAccount } from 'dashboard/composables/useAccount';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import QuotesAPI from 'dashboard/api/quotes';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';
import LockedFeaturePreview from 'dashboard/components-next/prontuario/LockedFeaturePreview.vue';
import { formatCents, STATUS_CLASSES, STATUSES } from './proposalMath';

// Propostas (Padrão plan): the clinic's proposals, filtered by status and
// patient. On Free: the sample with the upgrade invite.
const PER_PAGE = 25;

const { t } = useI18n();
const router = useRouter();
const { accountScopedRoute } = useAccount();
const { isFree } = useErpPlan();

const search = ref('');
const status = ref('');
const page = ref(1);
const quotes = ref([]);
const count = ref(0);
const loading = ref(false);
const error = ref(false);

const fetchQuotes = async () => {
  if (isFree.value) return;
  loading.value = true;
  error.value = false;
  try {
    const { data } = await QuotesAPI.list({
      q: search.value || undefined,
      status: status.value || undefined,
      page: page.value,
    });
    quotes.value = data.payload;
    count.value = data.meta.count;
  } catch {
    error.value = true;
  } finally {
    loading.value = false;
  }
};

const refetchFromStart = () => {
  if (page.value === 1) fetchQuotes();
  else page.value = 1;
};

watch(page, fetchQuotes, { immediate: true });
watch(status, refetchFromStart);
watch(search, debounce(refetchFromStart, 300));

const openQuote = id =>
  router.push(accountScopedRoute('management_proposal_show', { quoteId: id }));

const SELECT_CLASS =
  '!mb-0 h-10 px-3 text-sm rounded-lg bg-n-alpha-black2 outline outline-1 outline-n-weak text-n-slate-12 focus:outline-n-brand';
</script>

<template>
  <LockedFeaturePreview v-if="isFree" screen="proposals" />
  <div v-else class="flex flex-col w-full h-full overflow-y-auto bg-n-solid-1">
    <div class="px-6 pt-5 pb-4 border-b border-n-weak">
      <div class="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h1 class="m-0 text-2xl font-semibold text-n-slate-12">
            {{ t('PROPOSALS.TITLE') }}
          </h1>
          <p class="mt-1 mb-4 text-sm text-n-slate-11">
            {{ t('PROPOSALS.SUBTITLE') }}
          </p>
        </div>
        <Button
          :label="t('PROPOSALS.NEW')"
          icon="i-lucide-plus"
          size="sm"
          @click="openQuote('new')"
        />
      </div>
      <div class="flex flex-wrap gap-2">
        <Input
          v-model="search"
          class="max-w-sm"
          :placeholder="t('PROPOSALS.SEARCH')"
        />
        <select v-model="status" :class="SELECT_CLASS">
          <option value="">{{ t('PROPOSALS.ALL_STATUSES') }}</option>
          <option v-for="item in STATUSES" :key="item" :value="item">
            {{ t(`PROPOSALS.STATUS.${item}`) }}
          </option>
        </select>
      </div>
    </div>
    <div class="flex flex-col gap-2 px-6 py-4">
      <Spinner v-if="loading && !quotes.length" class="self-center" />
      <p v-else-if="error" class="text-sm text-n-ruby-11">
        {{ t('PROPOSALS.ERROR') }}
      </p>
      <p v-else-if="!quotes.length" class="text-sm text-n-slate-11">
        {{ t('PROPOSALS.EMPTY') }}
      </p>
      <button
        v-for="quote in quotes"
        :key="quote.id"
        type="button"
        class="flex flex-wrap items-center justify-between gap-2 px-3 py-2 text-left rounded-lg outline outline-1 outline-n-weak hover:bg-n-alpha-1"
        @click="openQuote(quote.id)"
      >
        <span class="flex items-center gap-2 text-sm text-n-slate-12">
          <span class="font-medium">{{ quote.display_number }}</span>
          {{ quote.patient.full_name }}
          <span
            class="px-2 text-xs leading-5 rounded"
            :class="STATUS_CLASSES[quote.status]"
          >
            {{ t(`PROPOSALS.STATUS.${quote.status}`) }}
          </span>
        </span>
        <span class="flex items-center gap-3 text-xs text-n-slate-11">
          <span>
            {{
              t('PROPOSALS.VALID_UNTIL', {
                date: format(parseISO(quote.valid_until), 'dd/MM/yyyy'),
              })
            }}
          </span>
          <span class="text-sm font-medium text-n-slate-12">
            {{ formatCents(quote.total_cents) }}
          </span>
        </span>
      </button>
    </div>
    <PaginationFooter
      v-if="count > PER_PAGE"
      v-model:current-page="page"
      :total-items="count"
      :items-per-page="PER_PAGE"
    />
  </div>
</template>
