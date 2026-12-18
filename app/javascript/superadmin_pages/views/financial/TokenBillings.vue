<script setup>
import { ref, computed, onMounted } from 'vue';
import { matchCategoryPrices } from '../../helpers/tokenCategoryMatcher';

const props = defineProps({
  componentData: {
    type: Object,
    default: () => ({}),
  },
});

const CATEGORY_LABELS = {
  text: 'Texto',
  media: 'Imagem, arquivo e transcrições',
  audio: 'Áudio',
};

const CATEGORIES = ['text', 'media', 'audio'];

const SAMPLE_CSV = '/downloads/token-usage-sample.csv';

const prices = ref([]);
const selectedPrices = ref({ text: '', media: '', audio: '' });
const selectedProducts = ref({ text: '', media: '', audio: '' });
const file = ref(null);
const preview = ref(null);
const description = ref('');
const period = ref('');
// Worked out by the server (day 5, or 4 days after a late issue).
const dueOn = ref('');
// Off: the saved card is charged on the due date by the daily job.
const chargeCards = ref(false);
const loading = ref(false);
const issuing = ref(false);
const error = ref(null);
const results = ref(null);

const csrfToken = () =>
  document.querySelector('meta[name="csrf-token"]')?.content ?? '';

const formatAmount = amount => {
  if (amount == null) return '—';
  return new Intl.NumberFormat('pt-BR', {
    style: 'currency',
    currency: 'BRL',
  }).format(amount / 100);
};

const formatNumber = value => new Intl.NumberFormat('pt-BR').format(value || 0);

// A product carries a one-off price and a monthly one, often of the same
// amount, so the picker asks for the product first and only then for which of
// its prices to charge.
const products = computed(() => {
  const byId = new Map();
  prices.value.forEach(price => {
    if (!byId.has(price.product_id)) {
      byId.set(price.product_id, {
        id: price.product_id,
        name: price.product_name || price.nickname || price.product_id,
      });
    }
  });
  return [...byId.values()].sort((a, b) => a.name.localeCompare(b.name));
});

const pricesOfProduct = productId =>
  prices.value.filter(price => price.product_id === productId);

const priceLabel = price =>
  `${formatAmount(price.unit_amount)} — ${
    price.recurring_interval ? 'Mensal' : 'Avulso'
  }`;

const onProductChange = category => {
  const options = pricesOfProduct(selectedProducts.value[category]);
  // One price under the product means there is nothing to choose.
  selectedPrices.value[category] = options.length === 1 ? options[0].id : '';
};

const fetchData = async () => {
  try {
    const res = await fetch(props.componentData.data_url, {
      headers: { Accept: 'application/json' },
      credentials: 'same-origin',
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);

    prices.value = body.prices || [];
    dueOn.value = body.due_on || '';
    // Last month's choice comes back filled in, so nobody re-picks it monthly.
    // What the team chose last month wins; otherwise the catalog is matched by
    // product name so the screen opens ready to import.
    const guessed = matchCategoryPrices(prices.value);
    CATEGORIES.forEach(category => {
      const priceId =
        body.selected_prices?.[category] || guessed[category] || '';
      selectedPrices.value[category] = priceId;
      selectedProducts.value[category] =
        prices.value.find(price => price.id === priceId)?.product_id || '';
    });
  } catch (e) {
    error.value = e.message;
  }
};

onMounted(() => {
  if (props.componentData.configured) fetchData();
});

const onFileChange = event => {
  file.value = event.target.files?.[0] || null;
  preview.value = null;
  results.value = null;
};

const allPricesChosen = computed(() =>
  CATEGORIES.every(category => selectedPrices.value[category])
);

// The period decides which customers were already billed, so a preview made
// for another period no longer holds.
const onPeriodChange = () => {
  preview.value = null;
};

const submitPreview = async () => {
  loading.value = true;
  error.value = null;
  results.value = null;
  try {
    const form = new FormData();
    form.append('file', file.value);
    form.append('period', period.value);
    CATEGORIES.forEach(category => {
      form.append(`prices[${category}]`, selectedPrices.value[category]);
    });

    const res = await fetch(props.componentData.preview_url, {
      method: 'POST',
      credentials: 'same-origin',
      headers: { Accept: 'application/json', 'X-CSRF-Token': csrfToken() },
      body: form,
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);

    preview.value = body;
  } catch (e) {
    error.value = e.message;
  } finally {
    loading.value = false;
  }
};

const billableLines = computed(() =>
  (preview.value?.lines || []).filter(line => line.billable)
);

const blockedLines = computed(() =>
  (preview.value?.lines || []).filter(line => !line.billable)
);

const submitIssue = async () => {
  issuing.value = true;
  error.value = null;
  try {
    const res = await fetch(props.componentData.create_url, {
      method: 'POST',
      credentials: 'same-origin',
      headers: {
        Accept: 'application/json',
        'Content-Type': 'application/json',
        'X-CSRF-Token': csrfToken(),
      },
      body: JSON.stringify({
        rows: preview.value.rows,
        prices: selectedPrices.value,
        description: description.value,
        period: period.value,
        charge_cards: chargeCards.value,
      }),
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);

    results.value = body;
    preview.value = null;
  } catch (e) {
    error.value = e.message;
  } finally {
    issuing.value = false;
  }
};

const statusLabel = status =>
  ({
    issued: 'Enviada por e-mail',
    charged: 'Cobrada no cartão',
    charge_failed: 'Cartão recusado',
    skipped: 'Ignorada',
    failed: 'Falhou',
  })[status] || status;

const STATUS_CLASSES = {
  issued: 'bg-green-50 text-green-700',
  charged: 'bg-green-50 text-green-700',
  charge_failed: 'bg-yellow-50 text-yellow-700',
  failed: 'bg-red-50 text-red-700',
};

// What the customer goes through: the saved card is charged (at once or on the
// due date), anyone without one pays through the link (or the boleto).
const collectionLabel = line =>
  line.card ? `Cartão ${line.card.brand} •••• ${line.card.last4}` : 'Link';

const dueOnLabel = computed(() => {
  if (!dueOn.value) return '—';
  const [year, month, day] = dueOn.value.split('-');
  return `${day}/${month}/${year}`;
});
</script>

<template>
  <div class="px-8 pt-7 pb-8">
    <div class="mb-6">
      <h1 class="font-display text-2xl font-semibold text-n-slate-12">
        Cobrança de tokens
      </h1>
      <p class="text-sm text-slate-500 mt-1">
        Importe a planilha de consumo do mês, confira os totais e só então emita
        as faturas. A importação não cobra nada — nada vai para o Stripe antes
        da sua confirmação.
      </p>
    </div>

    <div
      v-if="!componentData.configured"
      class="p-4 rounded border border-yellow-100 bg-yellow-50 text-sm text-yellow-700"
    >
      Stripe ainda não configurado. Salve a Stripe Secret Key em
      <a :href="componentData.settings_url" class="underline">
        Settings → Stripe
      </a>
      para liberar esta tela.
    </div>

    <template v-else>
      <div v-if="error" class="p-3 mb-4 rounded bg-red-50 text-sm text-red-700">
        {{ error }}
      </div>

      <div class="border border-slate-100 rounded-lg p-5 mb-6">
        <h2 class="text-sm font-medium text-slate-800 mb-3">
          1. Preço de cada categoria
        </h2>

        <div class="grid grid-cols-1 md:grid-cols-3 gap-3">
          <div
            v-for="category in CATEGORIES"
            :key="category"
            class="text-xs text-slate-500"
          >
            <span class="block font-medium text-slate-600">
              {{ CATEGORY_LABELS[category] }}
            </span>
            <label class="block mt-1">
              Produto
              <select
                v-model="selectedProducts[category]"
                class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm"
                @change="onProductChange(category)"
              >
                <option value="">— escolher —</option>
                <option
                  v-for="product in products"
                  :key="product.id"
                  :value="product.id"
                >
                  {{ product.name }}
                </option>
              </select>
            </label>
            <label class="block mt-2">
              Preço
              <select
                v-model="selectedPrices[category]"
                :disabled="!selectedProducts[category]"
                class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm disabled:bg-slate-25"
              >
                <option value="">— escolher —</option>
                <option
                  v-for="price in pricesOfProduct(selectedProducts[category])"
                  :key="price.id"
                  :value="price.id"
                >
                  {{ priceLabel(price) }}
                </option>
              </select>
            </label>
          </div>
        </div>

        <h2 class="text-sm font-medium text-slate-800 mt-5 mb-3">
          2. Planilha de consumo
        </h2>
        <p class="text-xs text-slate-500 mb-2">
          Colunas: accountid, accountname, texto, imagem arquivo e transcrições,
          audio.
          <a
            :href="SAMPLE_CSV"
            download="token-usage-sample.csv"
            class="text-n-brand underline ml-1"
          >
            Baixar um exemplo de csv.
          </a>
        </p>
        <input type="file" accept=".csv,text/csv" @change="onFileChange" />

        <label class="block text-xs text-slate-500 mt-4 max-w-xs">
          Período da cobrança
          <input
            v-model.trim="period"
            type="text"
            placeholder="2026-11"
            class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm"
            @input="onPeriodChange"
          />
          <span class="block mt-1 text-slate-400">
            Clientes que já têm fatura de tokens deste período ficam fora do
            lote.
          </span>
        </label>

        <div class="mt-4">
          <button
            type="button"
            class="px-3 py-1.5 rounded bg-n-brand text-n-primary-fg text-sm disabled:opacity-40"
            :disabled="!file || !allPricesChosen || !period || loading"
            @click="submitPreview"
          >
            {{ loading ? 'Calculando…' : 'Conferir totais' }}
          </button>
        </div>
      </div>

      <div v-if="preview" class="border border-slate-100 rounded-lg p-5 mb-6">
        <div class="flex items-baseline justify-between mb-4">
          <h2 class="text-sm font-medium text-slate-800">
            3. Conferência — {{ preview.billable_count }} cliente(s) a faturar
          </h2>
          <div class="text-right">
            <div class="text-xs text-slate-500">Total do lote</div>
            <div class="text-2xl font-medium text-slate-900">
              {{ formatAmount(preview.total_amount) }}
            </div>
          </div>
        </div>

        <table class="w-full text-sm">
          <thead>
            <tr class="text-left text-slate-500 border-b border-slate-100">
              <th class="py-2">Conta</th>
              <th class="py-2 text-right">Texto</th>
              <th class="py-2 text-right">Mídia</th>
              <th class="py-2 text-right">Áudio</th>
              <th class="py-2 text-right">Total</th>
              <th class="py-2 text-right">Cobrança</th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="line in billableLines"
              :key="line.account_id"
              class="border-b border-slate-50"
            >
              <td class="py-2 text-slate-900">
                {{ line.account_name }}
                <span class="text-xs text-slate-400"
                  >#{{ line.account_id }}</span
                >
              </td>
              <td class="py-2 text-right text-slate-600">
                {{ formatNumber(line.quantities.text) }}
              </td>
              <td class="py-2 text-right text-slate-600">
                {{ formatNumber(line.quantities.media) }}
              </td>
              <td class="py-2 text-right text-slate-600">
                {{ formatNumber(line.quantities.audio) }}
              </td>
              <td class="py-2 text-right text-slate-900">
                {{ formatAmount(line.total_amount) }}
              </td>
              <td class="py-2 text-right text-slate-600">
                {{ collectionLabel(line) }}
              </td>
            </tr>
          </tbody>
        </table>

        <div v-if="blockedLines.length" class="mt-4">
          <p class="text-xs text-yellow-700 mb-1">
            {{ blockedLines.length }} linha(s) fora do lote:
          </p>
          <ul class="text-xs text-yellow-700 list-disc pl-4">
            <li
              v-for="(line, index) in blockedLines"
              :key="`${line.account_id}-${index}`"
            >
              {{ line.account_name || 'conta ' + line.account_id }} —
              {{ line.issue }}
            </li>
          </ul>
        </div>

        <div class="grid grid-cols-1 md:grid-cols-3 gap-3 mt-5">
          <label class="block text-xs text-slate-500 md:col-span-2">
            Descrição da fatura
            <input
              v-model="description"
              type="text"
              placeholder="Cobrança Tokens - Julho/2026"
              class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm"
            />
          </label>
          <div class="block text-xs text-slate-500">
            Vencimento
            <p class="mt-1 py-1.5 text-sm text-slate-900">{{ dueOnLabel }}</p>
            <p>Cartão cobrado nesse dia; IA desligada 6 dias depois.</p>
          </div>
        </div>

        <label class="flex items-center gap-2 mt-4 text-sm text-slate-700">
          <input v-model="chargeCards" type="checkbox" />
          Cobrar na hora no cartão salvo (em vez de no vencimento)
        </label>

        <div class="flex items-center gap-3 mt-5">
          <button
            type="button"
            class="px-3 py-1.5 rounded bg-n-brand text-n-primary-fg text-sm disabled:opacity-40"
            :disabled="issuing || !preview.billable_count"
            @click="submitIssue"
          >
            {{
              issuing
                ? 'Emitindo…'
                : `Emitir ${preview.billable_count} fatura(s)`
            }}
          </button>
          <span class="text-xs text-slate-500">
            Quem tem cartão salvo é cobrado na hora; os demais recebem a fatura
            por e-mail. Nada disso pode ser desfeito em lote.
          </span>
        </div>
      </div>

      <div v-if="results" class="border border-slate-100 rounded-lg p-5">
        <h2 class="text-sm font-medium text-slate-800 mb-3">
          Resultado — {{ results.issued_count }} fatura(s) emitida(s)
        </h2>
        <table class="w-full text-sm">
          <thead>
            <tr class="text-left text-slate-500 border-b border-slate-100">
              <th class="py-2">Conta</th>
              <th class="py-2">Status</th>
              <th class="py-2">Fatura</th>
              <th class="py-2 text-right">Valor</th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="row in results.results"
              :key="row.account_id"
              class="border-b border-slate-50"
            >
              <td class="py-2 text-slate-900">{{ row.account_name }}</td>
              <td class="py-2">
                <span
                  class="text-xs px-2 py-1 rounded"
                  :class="
                    STATUS_CLASSES[row.status] || 'bg-slate-25 text-slate-600'
                  "
                >
                  {{ statusLabel(row.status) }}
                </span>
                <span v-if="row.error" class="text-xs text-slate-500 ml-2">
                  {{ row.error }}
                </span>
              </td>
              <td class="py-2">
                <a
                  v-if="row.invoice_url"
                  :href="row.invoice_url"
                  target="_blank"
                  rel="noopener noreferrer"
                  class="text-n-brand underline"
                >
                  {{ row.invoice_number || row.invoice_id }}
                </a>
                <span v-else class="text-slate-400">—</span>
              </td>
              <td class="py-2 text-right text-slate-700">
                {{ formatAmount(row.total_amount) }}
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </template>
  </div>
</template>
