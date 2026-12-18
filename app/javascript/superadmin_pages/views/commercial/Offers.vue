<script setup>
import { ref, computed, watch, onMounted } from 'vue';

const props = defineProps({
  componentData: {
    type: Object,
    default: () => ({}),
  },
});

const CYCLE_LABELS = {
  monthly: 'Mensal',
  semiannual: 'Semestral',
  annual: 'Anual',
};
const ADJUSTMENT_KINDS = [
  { value: 'percent', label: 'Desconto (%)' },
  { value: 'amount', label: 'Desconto (R$)' },
  { value: 'free', label: 'Cortesia' },
  { value: 'custom', label: 'Valor livre (R$)' },
];
const STATUS_LABELS = {
  draft: 'Rascunho',
  sent: 'Enviada',
  paid: 'Paga',
  expired: 'Vencida',
  cancelled: 'Cancelada',
};

const offers = ref([]);
const validityOptions = ref([7]);
const error = ref(null);

const accountSearch = ref('');
const accountResults = ref([]);
const customer = ref(null);

const quantities = ref({});
const setups = ref({});
const includeRenewal = ref(false);
const renewalCycle = ref('annual');
const adjustments = ref([]);
const validityDays = ref(7);

const preview = ref(null);
const previewError = ref(null);
const creating = ref(false);
const createdOffer = ref(null);
const copied = ref(false);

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
  const payload = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(payload.error || `HTTP ${res.status}`);
  return payload;
};

const money = cents =>
  new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' }).format(
    (cents || 0) / 100
  );

const formatDate = value =>
  value
    ? new Date(`${value}`.slice(0, 10) + 'T12:00:00').toLocaleDateString(
        'pt-BR'
      )
    : '';

const fetchOffers = async () => {
  try {
    const body = await request(props.componentData.data_url);
    offers.value = body.offers || [];
    validityOptions.value = body.validity_days || [7];
  } catch (e) {
    error.value = e.message;
  }
};

onMounted(fetchOffers);

let searchTimer = null;
watch(accountSearch, term => {
  clearTimeout(searchTimer);
  if (!term.trim()) {
    accountResults.value = [];
    return;
  }
  searchTimer = setTimeout(async () => {
    try {
      const url = `${props.componentData.accounts_url}?q=${encodeURIComponent(term.trim())}`;
      accountResults.value = (await request(url)).accounts || [];
    } catch (e) {
      error.value = e.message;
    }
  }, 300);
});

const resetOffer = () => {
  quantities.value = {};
  setups.value = {};
  includeRenewal.value = false;
  adjustments.value = [];
  preview.value = null;
  previewError.value = null;
  createdOffer.value = null;
};

const selectAccount = async account => {
  error.value = null;
  resetOffer();
  try {
    const url = `${props.componentData.customer_url}?account_id=${account.id}`;
    customer.value = await request(url);
    accountSearch.value = '';
    accountResults.value = [];
  } catch (e) {
    error.value = e.message;
  }
};

const changeCustomer = () => {
  customer.value = null;
  resetOffer();
};

const recurringCatalog = computed(() =>
  (customer.value?.catalog || []).filter(item => item.kind === 'recurring')
);
const oneOffCatalog = computed(() =>
  (customer.value?.catalog || []).filter(item => item.kind === 'one_off')
);

// Every item of the offer that can take an adjustment.
const adjustableItems = computed(() => {
  const items = [
    ...recurringCatalog.value
      .filter(item => Number(quantities.value[item.stripe_price_id]) > 0)
      .map(item => ({ key: item.stripe_price_id, name: item.name })),
    ...oneOffCatalog.value
      .filter(item => setups.value[item.stripe_price_id])
      .map(item => ({ key: item.stripe_price_id, name: item.name })),
  ];
  if (includeRenewal.value) items.push({ key: 'renewal', name: 'Renovação' });
  return items;
});

const addAdjustment = () => {
  adjustments.value.push({ key: '', kind: 'percent', value: '', reason: '' });
};

const removeAdjustment = index => {
  adjustments.value.splice(index, 1);
};

// Percent goes as typed; amounts in reais go in cents.
const adjustmentFor = key => {
  const row = adjustments.value.find(
    candidate =>
      candidate.key === key &&
      (candidate.kind === 'free' || `${candidate.value}`.trim() !== '')
  );
  if (!row) return undefined;
  const raw = Number(`${row.value}`.replace(',', '.')) || 0;
  const value =
    row.kind === 'percent' || row.kind === 'free' ? raw : Math.round(raw * 100);
  return { kind: row.kind, value, reason: row.reason };
};

const payload = computed(() => {
  if (!customer.value) return null;
  const recurring = recurringCatalog.value
    .filter(item => Number(quantities.value[item.stripe_price_id]) > 0)
    .map(item => ({
      price_id: item.stripe_price_id,
      quantity: Number(quantities.value[item.stripe_price_id]),
      adjustment: adjustmentFor(item.stripe_price_id),
    }));
  const oneOff = oneOffCatalog.value
    .filter(item => setups.value[item.stripe_price_id])
    .map(item => ({
      price_id: item.stripe_price_id,
      quantity: 1,
      adjustment: adjustmentFor(item.stripe_price_id),
    }));
  const renewal = includeRenewal.value
    ? {
        billing_cycle: renewalCycle.value,
        adjustment: adjustmentFor('renewal'),
      }
    : undefined;
  if (!recurring.length && !oneOff.length && !renewal) return null;
  return {
    account_id: customer.value.account.id,
    recurring,
    one_off: oneOff,
    renewal,
  };
});

let previewTimer = null;
watch(
  payload,
  value => {
    clearTimeout(previewTimer);
    createdOffer.value = null;
    if (!value) {
      preview.value = null;
      previewError.value = null;
      return;
    }
    previewTimer = setTimeout(async () => {
      try {
        preview.value = await request(props.componentData.preview_url, {
          method: 'POST',
          body: { offer: value },
        });
        previewError.value = null;
      } catch (e) {
        preview.value = null;
        previewError.value = e.message;
      }
    }, 400);
  },
  { deep: true }
);

const discountTotal = computed(() =>
  (preview.value?.items || []).reduce(
    (sum, item) => sum + (item.list_amount - item.amount),
    0
  )
);

const createOffer = async () => {
  creating.value = true;
  error.value = null;
  try {
    const body = await request(props.componentData.offers_url, {
      method: 'POST',
      body: { offer: { ...payload.value, validity_days: validityDays.value } },
    });
    createdOffer.value = body.offer;
    fetchOffers();
  } catch (e) {
    error.value = e.message;
  } finally {
    creating.value = false;
  }
};

const copyLink = async url => {
  await navigator.clipboard.writeText(url);
  copied.value = true;
  setTimeout(() => {
    copied.value = false;
  }, 2000);
};

const whatsappUrl = url =>
  `https://wa.me/?text=${encodeURIComponent(`Segue a sua oferta Auris: ${url}`)}`;

const cancelOffer = async offer => {
  // eslint-disable-next-line no-alert
  if (!window.confirm(`Cancelar a oferta #${offer.id}?`)) return;
  try {
    await request(`${props.componentData.offers_url}/${offer.id}/cancel`, {
      method: 'POST',
    });
    fetchOffers();
  } catch (e) {
    error.value = e.message;
  }
};

const adjustmentLabel = adjustment => {
  if (!adjustment) return '';
  if (adjustment.kind === 'free') return 'Cortesia';
  if (adjustment.kind === 'percent') return `Desconto ${adjustment.value}%`;
  if (adjustment.kind === 'amount')
    return `Desconto de ${money(adjustment.value)}`;
  return `Valor livre ${money(adjustment.value)}`;
};
</script>

<template>
  <div class="p-6 flex flex-col gap-6">
    <p
      v-if="error"
      class="rounded border border-red-200 bg-red-50 px-4 py-2 text-sm text-red-700"
    >
      {{ error }}
    </p>

    <div class="grid grid-cols-1 lg:grid-cols-5 gap-6 items-start">
      <div class="lg:col-span-3 flex flex-col gap-4">
        <section class="rounded-lg border border-slate-200 bg-white p-4">
          <h2 class="text-sm font-semibold text-slate-900">1. Cliente</h2>
          <div v-if="!customer" class="mt-3 relative">
            <input
              v-model="accountSearch"
              type="text"
              placeholder="Nome da clínica ou Account ID"
              class="w-full rounded border border-slate-300 px-3 py-2 text-sm"
            />
            <ul
              v-if="accountResults.length"
              class="absolute z-10 mt-1 w-full rounded border border-slate-200 bg-white shadow"
            >
              <li v-for="account in accountResults" :key="account.id">
                <button
                  type="button"
                  class="w-full px-3 py-2 text-left text-sm hover:bg-slate-50"
                  @click="selectAccount(account)"
                >
                  {{ account.name }}
                  <span class="text-slate-400">
                    · Account ID {{ account.id }}
                  </span>
                </button>
              </li>
            </ul>
          </div>
          <div v-else class="mt-3 flex flex-col text-sm">
            <div class="flex justify-between items-center pb-2">
              <span>
                <strong>{{ customer.account.name }}</strong>
                <span class="text-slate-400">
                  · Account ID {{ customer.account.id }}
                </span>
              </span>
              <button
                type="button"
                class="rounded bg-blue-50 px-2 py-0.5 text-xs text-blue-700"
                @click="changeCustomer"
              >
                trocar cliente
              </button>
            </div>
            <div class="flex justify-between border-t border-slate-100 py-2">
              <span class="text-slate-500">Plano atual</span>
              <span>
                {{ CYCLE_LABELS[customer.subscription.billing_cycle] }} · renova
                em {{ formatDate(customer.subscription.renews_on) }} (faltam
                {{ customer.subscription.months_remaining }}
                {{
                  customer.subscription.months_remaining === 1
                    ? 'mês'
                    : 'meses'
                }})
              </span>
            </div>
            <div class="flex justify-between border-t border-slate-100 py-2">
              <span class="text-slate-500">Hoje tem</span>
              <span class="text-right">
                {{
                  customer.subscription.items
                    .map(item => `${item.quantity} × ${item.name}`)
                    .join(' · ') || '—'
                }}
              </span>
            </div>
            <p
              v-if="customer.subscription.card_recurring"
              class="mt-2 rounded bg-amber-50 px-3 py-2 text-xs text-amber-800"
            >
              Cliente no cartão recorrente: adicionais e renovação seguem pelo
              Stripe. Aqui só setup.
            </p>
          </div>
        </section>

        <template v-if="customer">
          <section class="rounded-lg border border-slate-200 bg-white p-4">
            <h2 class="text-sm font-semibold text-slate-900">
              2. Adicionais recorrentes
              <span class="font-normal text-slate-400">
                (proporcional aos
                {{ customer.subscription.months_remaining }} meses até a
                renovação)
              </span>
            </h2>
            <div
              v-for="item in recurringCatalog"
              :key="item.stripe_price_id"
              class="flex items-center justify-between border-b border-slate-100 py-2 text-sm last:border-0"
            >
              <span>{{ item.name }}</span>
              <span class="flex items-center gap-3">
                <span class="text-xs text-slate-400">
                  {{ money(item.unit_amount) }} /
                  {{ CYCLE_LABELS[customer.subscription.billing_cycle] }}
                </span>
                <input
                  v-model="quantities[item.stripe_price_id]"
                  type="number"
                  min="0"
                  placeholder="0"
                  class="w-16 rounded border border-slate-300 px-2 py-1 text-center"
                />
              </span>
            </div>
            <p
              v-if="!recurringCatalog.length"
              class="mt-2 text-sm text-slate-400"
            >
              Nenhum adicional no ciclo do cliente.
            </p>
          </section>

          <section class="rounded-lg border border-slate-200 bg-white p-4">
            <h2 class="text-sm font-semibold text-slate-900">
              3. Setup
              <span class="font-normal text-slate-400">
                (cobrança única · parcela mínima de R$ 500)
              </span>
            </h2>
            <label
              v-for="item in oneOffCatalog"
              :key="item.stripe_price_id"
              class="flex items-center justify-between border-b border-slate-100 py-2 text-sm last:border-0"
            >
              <span class="flex items-center gap-2">
                <input v-model="setups[item.stripe_price_id]" type="checkbox" />
                {{ item.name }}
              </span>
              <span class="text-slate-500">{{ money(item.unit_amount) }}</span>
            </label>
          </section>

          <section class="rounded-lg border border-slate-200 bg-white p-4">
            <h2 class="text-sm font-semibold text-slate-900">
              4. Renovação
              <span class="font-normal text-slate-400">
                (vale a partir da próxima renovação,
                {{ formatDate(customer.renewal_due_on) }})
              </span>
            </h2>
            <div class="mt-2 flex items-center justify-between text-sm">
              <label class="flex items-center gap-2">
                <input v-model="includeRenewal" type="checkbox" />
                Incluir renovação
              </label>
              <span class="flex items-center gap-2">
                Plano
                {{ CYCLE_LABELS[customer.subscription.billing_cycle] }} para
                <select
                  v-model="renewalCycle"
                  class="rounded border border-slate-300 px-2 py-1"
                >
                  <option value="semiannual">Semestral</option>
                  <option value="annual">Anual</option>
                </select>
              </span>
            </div>
          </section>

          <section
            class="rounded-lg border-2 border-dashed border-blue-500 bg-white p-4"
          >
            <h2 class="text-sm font-semibold text-slate-900">
              5. Personalizar
            </h2>
            <div
              v-for="(row, index) in adjustments"
              :key="index"
              class="mt-2 grid grid-cols-12 items-end gap-2 text-sm"
            >
              <label class="col-span-3 flex flex-col text-xs text-slate-500">
                Item
                <select
                  v-model="row.key"
                  class="rounded border border-slate-300 px-2 py-1 text-sm text-slate-800"
                >
                  <option value="" disabled>Escolha</option>
                  <option
                    v-for="item in adjustableItems"
                    :key="item.key"
                    :value="item.key"
                  >
                    {{ item.name }}
                  </option>
                </select>
              </label>
              <label class="col-span-3 flex flex-col text-xs text-slate-500">
                Tipo
                <select
                  v-model="row.kind"
                  class="rounded border border-slate-300 px-2 py-1 text-sm text-slate-800"
                >
                  <option
                    v-for="kind in ADJUSTMENT_KINDS"
                    :key="kind.value"
                    :value="kind.value"
                  >
                    {{ kind.label }}
                  </option>
                </select>
              </label>
              <label class="col-span-2 flex flex-col text-xs text-slate-500">
                Valor
                <input
                  v-model="row.value"
                  :disabled="row.kind === 'free'"
                  type="text"
                  class="rounded border border-slate-300 px-2 py-1 text-sm text-slate-800"
                />
              </label>
              <label class="col-span-3 flex flex-col text-xs text-slate-500">
                Motivo (obrigatório)
                <input
                  v-model="row.reason"
                  type="text"
                  class="rounded border border-slate-300 px-2 py-1 text-sm text-slate-800"
                />
              </label>
              <button
                type="button"
                class="col-span-1 py-1 text-slate-400 hover:text-red-600"
                @click="removeAdjustment(index)"
              >
                ✕
              </button>
            </div>
            <button
              type="button"
              class="mt-3 text-sm text-blue-700 disabled:text-slate-300"
              :disabled="!adjustableItems.length"
              @click="addAdjustment"
            >
              + Adicionar ajuste
            </button>
            <p class="mt-2 text-xs text-slate-500">
              Desconto (R$ ou %), cortesia (item grátis) ou valor livre. Fica
              registrado quem, quanto e por quê.
            </p>
          </section>
        </template>
      </div>

      <div class="lg:col-span-2 flex flex-col gap-4">
        <section
          class="rounded-lg border border-slate-200 bg-white p-4 text-sm"
        >
          <h2 class="font-semibold text-slate-900">Resumo da oferta</h2>
          <p v-if="previewError" class="mt-2 text-red-600">
            {{ previewError }}
          </p>
          <p v-else-if="!preview" class="mt-2 text-slate-400">
            Escolha o cliente e os itens.
          </p>
          <template v-else>
            <div
              v-for="(item, index) in preview.items"
              :key="index"
              class="flex justify-between border-b border-slate-100 py-1.5"
            >
              <span>
                <template v-if="item.kind !== 'renewal'">
                  {{ item.quantity }} ×
                </template>
                {{ item.name }}
              </span>
              <span>{{ money(item.list_amount) }}</span>
            </div>
            <div
              v-if="discountTotal"
              class="flex justify-between border-b border-slate-100 py-1.5"
            >
              <span>
                Ajustes <span class="text-slate-400">(motivo registrado)</span>
              </span>
              <span class="text-green-600">− {{ money(discountTotal) }}</span>
            </div>
            <div class="flex justify-between pt-2 text-lg font-semibold">
              <span class="text-sm">Total</span>
              <span>{{ money(preview.amount) }}</span>
            </div>
          </template>
        </section>

        <section
          v-if="preview"
          class="rounded-lg border border-slate-200 bg-white p-4 text-sm"
        >
          <h2 class="font-semibold text-slate-900">
            Como o cliente pode pagar
          </h2>
          <div class="flex justify-between border-b border-slate-100 py-1.5">
            <span>Cartão sem juros</span>
            <span>
              até {{ preview.max_installments }}x de
              {{ money(Math.round(preview.amount / preview.max_installments)) }}
            </span>
          </div>
          <div class="flex justify-between border-b border-slate-100 py-1.5">
            <span>PIX à vista</span>
            <span>{{ money(preview.pix_amount) }}</span>
          </div>
          <div
            v-if="preview.blocks.one_off"
            class="flex justify-between py-1.5 text-xs text-slate-400"
          >
            <span>Setup parcelado</span>
            <span>parcelas de no mínimo R$ 500</span>
          </div>
        </section>

        <section
          class="rounded-lg border border-slate-200 bg-white p-4 text-sm"
        >
          <h2 class="font-semibold text-slate-900">Link</h2>
          <div class="mt-2 flex items-center justify-between">
            <span>Validade do link</span>
            <select
              v-model="validityDays"
              class="rounded border border-slate-300 px-2 py-1"
            >
              <option v-for="days in validityOptions" :key="days" :value="days">
                {{ days }} dias
              </option>
            </select>
          </div>
          <button
            type="button"
            class="mt-3 w-full rounded bg-blue-600 px-3 py-2 font-medium text-white disabled:bg-slate-300"
            :disabled="!preview || creating || !!createdOffer"
            @click="createOffer"
          >
            {{ creating ? 'Gerando…' : 'Gerar link para o cliente' }}
          </button>
          <div v-if="createdOffer" class="mt-3 flex flex-col gap-2">
            <input
              :value="createdOffer.public_url"
              readonly
              class="w-full rounded border border-slate-300 px-2 py-1 text-xs"
            />
            <div class="flex gap-2">
              <button
                type="button"
                class="flex-1 rounded border border-blue-600 px-3 py-1.5 text-blue-700"
                @click="copyLink(createdOffer.public_url)"
              >
                {{ copied ? 'Copiado!' : 'Copiar link' }}
              </button>
              <a
                :href="whatsappUrl(createdOffer.public_url)"
                target="_blank"
                rel="noopener noreferrer"
                class="flex-1 rounded border border-blue-600 px-3 py-1.5 text-center text-blue-700"
              >
                Enviar por WhatsApp
              </a>
            </div>
          </div>
          <p
            class="mt-3 rounded border border-amber-200 bg-amber-50 px-3 py-2 text-xs text-slate-700"
          >
            O cliente vê itens e valores, aceita os Termos e paga. Nada muda na
            conta até o pagamento.
          </p>
        </section>
      </div>
    </div>

    <section class="rounded-lg border border-slate-200 bg-white p-4 text-sm">
      <h2 class="font-semibold text-slate-900">Ofertas recentes</h2>
      <table class="mt-3 w-full text-left">
        <thead class="text-xs text-slate-500">
          <tr>
            <th class="py-1">#</th>
            <th class="py-1">Cliente</th>
            <th class="py-1">Itens e ajustes</th>
            <th class="py-1">Total</th>
            <th class="py-1">Status</th>
            <th class="py-1">Criada por</th>
            <th class="py-1" />
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="offer in offers"
            :key="offer.id"
            class="border-t border-slate-100 align-top"
          >
            <td class="py-2">{{ offer.id }}</td>
            <td class="py-2">{{ offer.account.name }}</td>
            <td class="py-2">
              <div v-for="(item, index) in offer.items" :key="index">
                {{ item.name }}
                <span v-if="item.adjustment" class="text-xs text-slate-500">
                  · {{ adjustmentLabel(item.adjustment) }}:
                  {{ money(item.list_amount) }} → {{ money(item.amount) }} ·
                  {{ item.adjustment.reason }} ({{ item.adjustment.by }})
                </span>
              </div>
            </td>
            <td class="py-2 whitespace-nowrap">{{ money(offer.amount) }}</td>
            <td class="py-2">
              {{ STATUS_LABELS[offer.status] }}
              <span class="block text-xs text-slate-400">
                até {{ formatDate(offer.expires_at) }}
              </span>
            </td>
            <td class="py-2">{{ offer.created_by }}</td>
            <td class="py-2 whitespace-nowrap">
              <button
                type="button"
                class="text-blue-700"
                @click="copyLink(offer.public_url)"
              >
                Copiar link
              </button>
              <button
                v-if="offer.status === 'sent'"
                type="button"
                class="ml-3 text-red-600"
                @click="cancelOffer(offer)"
              >
                Cancelar
              </button>
            </td>
          </tr>
          <tr v-if="!offers.length">
            <td colspan="7" class="py-3 text-slate-400">
              Nenhuma oferta ainda.
            </td>
          </tr>
        </tbody>
      </table>
    </section>
  </div>
</template>
