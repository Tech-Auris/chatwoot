<script setup>
import { ref, computed, onMounted, watch } from 'vue';

const props = defineProps({
  componentData: {
    type: Object,
    default: () => ({}),
  },
});

const STATUS_LABELS = {
  scheduled: 'programado',
  notified: 'clientes avisados',
  applied: 'aplicado',
  cancelled: 'cancelado',
};

const ITEM_STATUS_LABELS = {
  pending: 'aguardando e-mail',
  notified: 'avisado',
  applied: 'aplicado',
  skipped: 'pulado',
  failed: 'falhou',
  excluded: 'não reajustado',
};

const ITEM_STATUS_CLASSES = {
  applied: 'bg-green-50 text-green-700',
  notified: 'bg-green-50 text-green-700',
  failed: 'bg-red-50 text-red-700',
  skipped: 'bg-yellow-50 text-yellow-700',
};

const products = ref([]);
const history = ref([]);
const earliestEffectiveOn = ref('');
const noticeDays = ref(30);
const loading = ref(false);
const error = ref(null);

const form = ref({ productId: '', newAmount: '', effectiveOn: '' });
const rows = ref([]);
const unlinkedCount = ref(0);
const previewLoading = ref(false);
const previewError = ref(null);
const saving = ref(false);
const expandedId = ref(null);

const csrfToken = () =>
  document.querySelector('meta[name="csrf-token"]')?.content ?? '';

const request = async (url, { method = 'GET', body } = {}) => {
  const res = await fetch(url, {
    method,
    credentials: 'same-origin',
    headers: {
      Accept: 'application/json',
      'Content-Type': 'application/json',
      'X-CSRF-Token': csrfToken(),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const json = await res.json().catch(() => ({}));
  if (!res.ok) {
    const failure = new Error(json.error || `HTTP ${res.status}`);
    failure.status = res.status;
    throw failure;
  }
  return json;
};

const formatAmount = cents => {
  if (cents == null) return '—';
  return new Intl.NumberFormat('pt-BR', {
    style: 'currency',
    currency: 'BRL',
  }).format(cents / 100);
};

// Dates come as YYYY-MM-DD; parsing them as local dates avoids the day shift
// `new Date('2027-02-01')` would give in São Paulo.
const formatDate = value => {
  if (!value) return '—';
  const [year, month, day] = value.slice(0, 10).split('-');
  return `${day}/${month}/${year}`;
};

const formatDateTime = value =>
  value ? new Date(value).toLocaleString('pt-BR') : '—';

// "550", "550,00" or "1.550,90" → cents.
const toCents = value => {
  const normalized = String(value ?? '')
    .trim()
    .replace(/\./g, '')
    .replace(',', '.');
  if (!normalized) return null;
  const number = Number(normalized);
  return Number.isFinite(number) && number > 0
    ? Math.round(number * 100)
    : null;
};

const toReais = cents => (cents / 100).toFixed(2).replace('.', ',');

const product = computed(() =>
  products.value.find(item => item.id === form.value.productId)
);
const newUnitAmount = computed(() => toCents(form.value.newAmount));

const percent = computed(() => {
  if (!product.value || !newUnitAmount.value) return null;
  return (newUnitAmount.value / product.value.unit_amount - 1) * 100;
});

const percentLabel = computed(() => {
  if (percent.value === null) return '';
  const sign = percent.value >= 0 ? '+' : '';
  return `${sign}${percent.value.toFixed(1).replace('.', ',')}%`;
});

const notifyOn = computed(() => {
  if (!form.value.effectiveOn) return null;
  const [year, month, day] = form.value.effectiveOn.split('-').map(Number);
  const date = new Date(year, month - 1, day - noticeDays.value);
  return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
});

const dateValid = computed(
  () =>
    !!form.value.effectiveOn &&
    form.value.effectiveOn >= earliestEffectiveOn.value
);

const rowNewAmount = row =>
  row.state === 'review' ? toCents(row.typedAmount) : row.new_amount;

const lineTotal = (amount, row) =>
  amount == null ? null : amount * (row.quantity || 1);

// What the customer pays below the table price today, for the eye only.
const discount = row => {
  if (!product.value) return '—';
  const table = product.value.unit_amount * (row.quantity || 1);
  const off = 1 - lineTotal(row.old_amount, row) / table;
  return off > 0.005 ? `${Math.round(off * 100)}%` : '—';
};

const pendingReview = computed(() =>
  rows.value.filter(
    row => row.state === 'review' && !row.excluded && !rowNewAmount(row)
  )
);

const includedRows = computed(() => rows.value.filter(row => !row.excluded));
const totalToday = computed(() =>
  includedRows.value.reduce(
    (sum, row) => sum + lineTotal(row.old_amount, row),
    0
  )
);
const totalAfter = computed(() =>
  includedRows.value.reduce(
    (sum, row) => sum + (lineTotal(rowNewAmount(row), row) || 0),
    0
  )
);

const canSchedule = computed(
  () =>
    !saving.value &&
    rows.value.length > 0 &&
    dateValid.value &&
    !!newUnitAmount.value &&
    pendingReview.value.length === 0
);

const fetchData = async () => {
  loading.value = true;
  error.value = null;
  try {
    const body = await request(props.componentData.data_url);
    products.value = body.products || [];
    history.value = body.history || [];
    earliestEffectiveOn.value = body.earliest_effective_on;
    noticeDays.value = body.notice_days;
    if (!form.value.productId && products.value.length) {
      form.value.productId = products.value[0].id;
    }
  } catch (e) {
    error.value = e.message;
  } finally {
    loading.value = false;
  }
};

onMounted(() => {
  if (props.componentData.configured) fetchData();
});

// The preview belongs to the product and value it was computed for.
watch(
  () => [form.value.productId, form.value.newAmount],
  () => {
    rows.value = [];
  }
);

const loadPreview = async () => {
  previewLoading.value = true;
  previewError.value = null;
  try {
    const body = await request(props.componentData.preview_url, {
      method: 'POST',
      body: {
        stripe_product_id: product.value.id,
        old_unit_amount: product.value.unit_amount,
        new_unit_amount: newUnitAmount.value,
      },
    });
    rows.value = (body.rows || []).map(row => ({
      ...row,
      excluded: false,
      typedAmount: row.state === 'review' ? toReais(row.new_amount) : '',
    }));
    unlinkedCount.value = body.unlinked_count || 0;
  } catch (e) {
    previewError.value = e.message;
  } finally {
    previewLoading.value = false;
  }
};

// Picking another line of a review row suggests its adjusted value.
const selectLine = (row, lineId) => {
  const line = row.lines.find(
    item => item.stripe_subscription_item_id === lineId
  );
  Object.assign(row, {
    stripe_subscription_item_id: line.stripe_subscription_item_id,
    old_amount: line.old_amount,
    quantity: line.quantity,
    typedAmount: toReais(line.new_amount),
  });
};

const overrides = () =>
  Object.fromEntries(
    rows.value
      .filter(row => row.excluded || row.state === 'review')
      .map(row => [
        row.stripe_subscription_id,
        row.excluded
          ? { excluded: true }
          : {
              new_amount: rowNewAmount(row),
              stripe_subscription_item_id: row.stripe_subscription_item_id,
            },
      ])
  );

const schedule = async () => {
  const message =
    `Programar o reajuste de ${product.value.name} para ${formatDate(form.value.effectiveOn)}? ` +
    `${includedRows.value.length} clientes recebem o e-mail em ${formatDate(notifyOn.value)}. ` +
    'Lembre de atualizar o preço de tabela no catálogo na data, para as novas propostas.';
  // eslint-disable-next-line no-alert
  if (!window.confirm(message)) return;

  saving.value = true;
  previewError.value = null;
  try {
    await request(props.componentData.create_url, {
      method: 'POST',
      body: {
        stripe_product_id: product.value.id,
        product_name: product.value.name,
        old_unit_amount: product.value.unit_amount,
        new_unit_amount: newUnitAmount.value,
        currency: product.value.currency,
        effective_on: form.value.effectiveOn,
        overrides: overrides(),
      },
    });
    rows.value = [];
    form.value = { ...form.value, newAmount: '', effectiveOn: '' };
    await fetchData();
  } catch (e) {
    previewError.value = e.message;
  } finally {
    saving.value = false;
  }
};

const cancelAdjustment = async (adjustment, confirm = false) => {
  const url = `${props.componentData.cancel_url}/${adjustment.id}/cancel`;
  try {
    await request(url, { method: 'POST', body: { confirm } });
    await fetchData();
  } catch (e) {
    if (e.status === 409) {
      // eslint-disable-next-line no-alert
      const confirmed = window.confirm(
        'Os clientes já receberam o e-mail deste reajuste. Cancelar mesmo assim? Nenhum aviso de cancelamento é enviado.'
      );
      if (confirmed) await cancelAdjustment(adjustment, true);
      return;
    }
    error.value = e.message;
  }
};

const emailedCount = adjustment =>
  adjustment.items.filter(item => item.emailed_at).length;

const canCancel = adjustment =>
  ['scheduled', 'notified'].includes(adjustment.status);

const toggleExpanded = id => {
  expandedId.value = expandedId.value === id ? null : id;
};
</script>

<template>
  <div class="px-8 pt-7 pb-8">
    <div class="mb-6">
      <h1 class="font-display text-2xl font-semibold text-n-slate-12">
        Reajuste do plano mensal
      </h1>
      <p class="text-sm text-slate-500 mt-1">
        O e-mail sai {{ noticeDays }} dias antes da data. O Stripe passa a
        cobrar o novo valor na primeira cobrança depois dela.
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
      <div
        v-if="error"
        class="mb-4 p-3 rounded border border-red-100 bg-red-50 text-sm text-red-700"
      >
        {{ error }}
      </div>

      <p v-if="loading && !products.length" class="text-sm text-slate-500">
        Carregando…
      </p>

      <div v-else class="flex flex-wrap items-end gap-3">
        <label class="block text-sm text-slate-600">
          Produto (plano mensal)
          <select
            v-model="form.productId"
            class="mt-1 block w-64 border border-slate-200 rounded px-2 py-1.5 text-sm"
          >
            <option v-for="item in products" :key="item.id" :value="item.id">
              {{ item.name }}
            </option>
          </select>
        </label>
        <label class="block text-sm text-slate-600">
          Valor de tabela atual
          <input
            :value="product ? formatAmount(product.unit_amount) : '—'"
            disabled
            class="mt-1 block w-36 border border-slate-100 bg-slate-25 rounded px-2 py-1.5 text-sm"
          />
        </label>
        <label class="block text-sm text-slate-600">
          Novo valor (R$)
          <input
            v-model="form.newAmount"
            placeholder="550,00"
            class="mt-1 block w-32 border border-slate-200 rounded px-2 py-1.5 text-sm"
          />
        </label>
        <label class="block text-sm text-slate-600">
          Vale a partir de
          <input
            v-model="form.effectiveOn"
            type="date"
            :min="earliestEffectiveOn"
            class="mt-1 block w-40 border border-slate-200 rounded px-2 py-1.5 text-sm"
          />
        </label>
        <button
          type="button"
          class="px-3 py-1.5 rounded border border-slate-200 text-sm text-slate-700 disabled:opacity-40"
          :disabled="!product || !newUnitAmount || previewLoading"
          @click="loadPreview"
        >
          {{ previewLoading ? 'Calculando…' : 'Ver prévia' }}
        </button>
      </div>

      <p class="text-xs text-slate-500 mt-3">
        <template v-if="percent !== null">
          Reajuste de
          <strong>{{ percentLabel }}.</strong>
        </template>
        A data mais próxima permitida é
        {{ formatDate(earliestEffectiveOn) }} ({{ noticeDays }} dias a partir de
        hoje).
        <template v-if="dateValid">
          E-mail programado para
          <strong>{{ formatDate(notifyOn) }}, 07h.</strong>
        </template>
        <span v-else-if="form.effectiveOn" class="text-red-600">
          Escolha uma data a partir de {{ formatDate(earliestEffectiveOn) }}.
        </span>
      </p>

      <p v-if="previewError" class="text-sm text-red-600 mt-3">
        {{ previewError }}
      </p>

      <template v-if="rows.length">
        <h2 class="text-sm font-medium text-slate-900 mt-6 mb-2">
          Prévia por cliente ({{ rows.length }} assinaturas mensais ativas)
        </h2>
        <p v-if="unlinkedCount" class="text-xs text-yellow-700 mb-2">
          {{ unlinkedCount }} assinatura(s) mensal(is) sem conta vinculada ficam
          de fora. Vincule em Financeiro → Customer links.
        </p>

        <table class="w-full text-sm">
          <thead>
            <tr
              class="text-left text-xs uppercase text-slate-500 border-b border-slate-100"
            >
              <th class="py-2">Cliente</th>
              <th class="py-2">Desconto atual</th>
              <th class="py-2 text-right">Paga hoje</th>
              <th class="py-2 text-right">Passa a pagar</th>
              <th class="py-2" />
              <th class="py-2 text-right">Não reajustar</th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="row in rows"
              :key="row.stripe_subscription_id"
              class="border-b border-slate-50 align-top"
              :class="{ 'opacity-50': row.excluded }"
            >
              <td class="py-2">
                <div class="text-slate-900">
                  {{ row.account_name }}
                  <span v-if="row.manual" class="text-xs text-slate-400">
                    (assinatura manual)
                  </span>
                </div>
                <select
                  v-if="row.state === 'review' && row.lines.length > 1"
                  :value="row.stripe_subscription_item_id"
                  class="mt-1 border border-slate-200 rounded px-1 py-0.5 text-xs"
                  @change="selectLine(row, $event.target.value)"
                >
                  <option
                    v-for="line in row.lines"
                    :key="line.stripe_subscription_item_id"
                    :value="line.stripe_subscription_item_id"
                  >
                    {{ line.name || 'Linha sem nome' }} —
                    {{ formatAmount(line.old_amount) }}
                  </option>
                </select>
              </td>
              <td class="py-2 text-slate-600">{{ discount(row) }}</td>
              <td class="py-2 text-right text-slate-700">
                {{ formatAmount(lineTotal(row.old_amount, row)) }}
              </td>
              <td class="py-2 text-right">
                <input
                  v-if="row.state === 'review'"
                  v-model="row.typedAmount"
                  :disabled="row.excluded"
                  class="w-28 border border-slate-200 rounded px-2 py-1 text-sm text-right"
                />
                <strong v-else class="text-slate-900">
                  {{ formatAmount(lineTotal(row.new_amount, row)) }}
                </strong>
              </td>
              <td class="py-2 pl-3">
                <span
                  class="text-xs px-2 py-1 rounded"
                  :class="
                    row.state === 'review'
                      ? 'bg-yellow-50 text-yellow-700'
                      : 'bg-green-50 text-green-700'
                  "
                >
                  {{ row.state === 'review' ? 'revisar' : 'ok' }}
                </span>
              </td>
              <td class="py-2 text-right">
                <input v-model="row.excluded" type="checkbox" />
              </td>
            </tr>
            <tr class="font-medium text-slate-900">
              <td class="py-2" colspan="2">Total mensal</td>
              <td class="py-2 text-right">{{ formatAmount(totalToday) }}</td>
              <td class="py-2 text-right">{{ formatAmount(totalAfter) }}</td>
              <td colspan="2" />
            </tr>
          </tbody>
        </table>

        <p v-if="pendingReview.length" class="text-xs text-yellow-700 mt-2">
          Informe o valor de {{ pendingReview.length }} cliente(s) marcado(s)
          como "revisar" ou tire-o(s) do reajuste.
        </p>

        <div class="flex gap-2 mt-4">
          <button
            type="button"
            class="px-3 py-1.5 rounded bg-n-brand text-n-primary-fg text-sm disabled:opacity-40"
            :disabled="!canSchedule"
            @click="schedule"
          >
            {{ saving ? 'Programando…' : 'Programar reajuste' }}
          </button>
          <button
            type="button"
            class="px-3 py-1.5 rounded border border-slate-200 text-sm text-slate-700"
            @click="rows = []"
          >
            Cancelar
          </button>
        </div>
      </template>

      <p
        v-else-if="!previewLoading && product && newUnitAmount"
        class="text-xs text-slate-400 mt-4"
      >
        Clique em "Ver prévia" para ver quanto cada cliente vai pagar.
      </p>

      <h2 class="text-sm font-medium text-slate-900 mt-8 mb-2">Histórico</h2>
      <p v-if="!history.length" class="text-sm text-slate-500">
        Nenhum reajuste programado ainda.
      </p>
      <table v-else class="w-full text-sm">
        <thead>
          <tr
            class="text-left text-xs uppercase text-slate-500 border-b border-slate-100"
          >
            <th class="py-2">Data do novo valor</th>
            <th class="py-2">Produto</th>
            <th class="py-2">De → para</th>
            <th class="py-2">Programado por</th>
            <th class="py-2">E-mails</th>
            <th class="py-2">Status</th>
            <th class="py-2 text-right">Ação</th>
          </tr>
        </thead>
        <tbody>
          <template v-for="adjustment in history" :key="adjustment.id">
            <tr class="border-b border-slate-50">
              <td class="py-2">{{ formatDate(adjustment.effective_on) }}</td>
              <td class="py-2">{{ adjustment.product_name }}</td>
              <td class="py-2">
                {{ formatAmount(adjustment.old_unit_amount) }} →
                {{ formatAmount(adjustment.new_unit_amount) }}
              </td>
              <td class="py-2">
                {{ adjustment.created_by_name || '—' }} ·
                {{ formatDateTime(adjustment.created_at) }}
              </td>
              <td class="py-2">
                {{ emailedCount(adjustment) }} enviados
                <span class="text-xs text-slate-400">
                  (em {{ formatDate(adjustment.notify_on) }})
                </span>
              </td>
              <td class="py-2">
                {{ STATUS_LABELS[adjustment.status] || adjustment.status }}
                <div
                  v-if="adjustment.applied_at || adjustment.cancelled_at"
                  class="text-xs text-slate-400"
                >
                  {{
                    formatDateTime(
                      adjustment.applied_at || adjustment.cancelled_at
                    )
                  }}
                </div>
              </td>
              <td class="py-2 text-right whitespace-nowrap">
                <button
                  type="button"
                  class="text-xs text-n-brand"
                  @click="toggleExpanded(adjustment.id)"
                >
                  {{ expandedId === adjustment.id ? 'Ocultar' : 'Clientes' }}
                </button>
                <button
                  v-if="canCancel(adjustment)"
                  type="button"
                  class="ml-3 text-xs text-red-600"
                  @click="cancelAdjustment(adjustment)"
                >
                  Cancelar
                </button>
              </td>
            </tr>
            <tr v-if="expandedId === adjustment.id">
              <td colspan="7" class="pb-4">
                <table class="w-full text-xs bg-slate-25">
                  <thead>
                    <tr class="text-left text-slate-500">
                      <th class="p-2">Cliente</th>
                      <th class="p-2">De → para</th>
                      <th class="p-2">Situação</th>
                      <th class="p-2">E-mail</th>
                      <th class="p-2">Aplicado</th>
                    </tr>
                  </thead>
                  <tbody>
                    <tr
                      v-for="item in adjustment.items"
                      :key="item.id"
                      class="align-top"
                    >
                      <td class="p-2 text-slate-900">
                        {{ item.account_name }}
                      </td>
                      <td class="p-2">
                        {{ formatAmount(item.old_amount * item.quantity) }} →
                        {{
                          item.new_amount == null
                            ? '—'
                            : formatAmount(item.new_amount * item.quantity)
                        }}
                      </td>
                      <td class="p-2">
                        <span
                          class="px-2 py-0.5 rounded"
                          :class="
                            ITEM_STATUS_CLASSES[item.status] ||
                            'bg-white text-slate-600'
                          "
                        >
                          {{ ITEM_STATUS_LABELS[item.status] || item.status }}
                        </span>
                        <div v-if="item.error" class="text-red-600 mt-1">
                          {{ item.error }}
                        </div>
                      </td>
                      <td class="p-2">
                        <template v-if="item.emailed_at">
                          {{ formatDateTime(item.emailed_at) }}
                          <div class="text-slate-400">
                            {{ item.recipients.join(', ') }}
                          </div>
                        </template>
                        <template v-else>—</template>
                      </td>
                      <td class="p-2">{{ formatDateTime(item.applied_at) }}</td>
                    </tr>
                  </tbody>
                </table>
              </td>
            </tr>
          </template>
        </tbody>
      </table>
    </template>
  </div>
</template>
