<script setup>
import { ref, computed, onMounted } from 'vue';

// "Cadastrar assinatura": puts a semiannual or annual customer hired before
// the proposals into the renewals. Two steps: the form, filled from the last
// Stripe subscription, and the summary the server prices at the list price.
const props = defineProps({
  registrationUrl: { type: String, required: true },
});

const emit = defineEmits(['close', 'registered']);

const CYCLES = { semiannual: 'Semestral', annual: 'Anual' };
const METHODS = { pix: 'PIX', card: 'Cartão parcelado', boleto: 'Boleto' };

const accounts = ref([]);
const products = ref([]);
const accountId = ref('');
const billingCycle = ref('annual');
const dueOn = ref('');
const paymentMethod = ref('pix');
const lines = ref([]);
const negotiatedAmount = ref('');
const negotiatedReason = ref('');
const renewing = ref(false);
const suggested = ref(null);
const preview = ref(null);
const busy = ref(false);
const error = ref(null);

const csrfToken = () =>
  document.querySelector('meta[name="csrf-token"]')?.content ?? '';

const request = async (url, payload) => {
  busy.value = true;
  error.value = null;
  try {
    const res = await fetch(url, {
      method: payload ? 'POST' : 'GET',
      credentials: 'same-origin',
      headers: {
        Accept: 'application/json',
        'Content-Type': 'application/json',
        'X-CSRF-Token': csrfToken(),
      },
      body: payload && JSON.stringify(payload),
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);
    return body;
  } catch (e) {
    error.value = e.message;
    return null;
  } finally {
    busy.value = false;
  }
};

const addLine = () => {
  lines.value.push({ productId: '', quantity: 1, price: '' });
};

const removeLine = index => {
  lines.value.splice(index, 1);
};

onMounted(async () => {
  addLine();
  const body = await request(`${props.registrationUrl}/options`);
  if (!body) return;
  accounts.value = body.accounts;
  products.value = body.products;
});

const toCents = reais => {
  const text = String(reais).trim();
  const plain = text.includes(',')
    ? text.replace(/\./g, '').replace(',', '.')
    : text;
  return plain ? Math.round(Number(plain) * 100) : null;
};

const toReais = cents => (cents / 100).toFixed(2).replace('.', ',');

// A product archived in Stripe is still what the customer has.
const keepProduct = item => {
  if (products.value.some(product => product.id === item.stripe_product_id))
    return;
  products.value.push({
    id: item.stripe_product_id,
    name: item.name || item.stripe_product_id,
    kind: 'addon',
  });
};

const loadSuggestion = async () => {
  const requested = accountId.value;
  suggested.value = null;
  renewing.value = false;
  dueOn.value = '';
  lines.value = [];
  addLine();
  const body = await request(
    `${props.registrationUrl}/suggestion?account_id=${requested}`
  );
  if (!body || requested !== accountId.value) return;

  const { suggestion } = body;
  suggested.value = Boolean(suggestion);
  if (!suggestion) return;

  billingCycle.value = suggestion.billing_cycle || 'annual';
  dueOn.value = suggestion.due_on || '';
  paymentMethod.value = suggestion.payment_method;
  renewing.value = suggestion.renewing;
  suggestion.items.forEach(keepProduct);
  lines.value = suggestion.items.map(item => ({
    productId: item.stripe_product_id,
    quantity: item.quantity,
    price: item.unit_amount ? toReais(item.unit_amount) : '',
  }));
};

const payload = computed(() => ({
  account_id: accountId.value,
  billing_cycle: billingCycle.value,
  due_on: dueOn.value,
  payment_method: paymentMethod.value,
  items: lines.value.map(line => {
    const product = products.value.find(({ id }) => id === line.productId);
    return {
      stripe_product_id: line.productId,
      name: product?.name,
      kind: product?.kind,
      quantity: line.quantity,
      unit_amount: toCents(line.price),
    };
  }),
  amount_override: toCents(negotiatedAmount.value),
  override_reason: negotiatedReason.value,
}));

const review = async () => {
  if (
    [
      payload.value.amount_override,
      ...payload.value.items.map(item => item.unit_amount),
    ].some(Number.isNaN)
  ) {
    error.value = 'Valor inválido. Use o formato 1.234,56.';
    return;
  }
  const body = await request(`${props.registrationUrl}/preview`, payload.value);
  if (body) preview.value = body.preview;
};

const confirm = async () => {
  const body = await request(props.registrationUrl, payload.value);
  if (body) emit('registered');
};

const back = () => {
  preview.value = null;
  error.value = null;
};

const accountName = computed(
  () => accounts.value.find(({ id }) => id === accountId.value)?.name
);

const formatAmount = cents =>
  new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' }).format(
    cents / 100
  );

const formatDate = isoDate => isoDate.split('-').reverse().join('/');
</script>

<template>
  <div
    class="fixed inset-0 bg-black/40 flex items-center justify-center p-6 z-50"
  >
    <div
      class="bg-white rounded-lg w-full max-w-2xl max-h-full overflow-y-auto p-5"
    >
      <h2 class="text-base font-medium text-slate-900">Cadastrar assinatura</h2>
      <p class="text-sm text-slate-500 mt-1">
        Para clientes antigos, semestrais ou anuais, contratados sem proposta. A
        partir do cadastro o cliente recebe os avisos 15, 5 e 1 dia antes do
        vencimento; sem pagamento, a IA é desligada no vencimento e a conta é
        suspensa 10 dias depois.
      </p>

      <div
        v-if="error"
        class="p-3 mt-4 rounded bg-red-50 text-sm text-red-700"
        data-test-id="registration-error"
      >
        {{ error }}
      </div>

      <form v-if="!preview" @submit.prevent="review">
        <label class="block mt-4 text-sm text-slate-600">
          Conta
          <select
            v-model="accountId"
            required
            data-test-id="registration-account"
            class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm"
            @change="loadSuggestion"
          >
            <option value="" disabled>Escolha a conta</option>
            <option
              v-for="account in accounts"
              :key="account.id"
              :value="account.id"
            >
              {{ account.name }} (#{{ account.id }})
            </option>
          </select>
        </label>
        <p class="mt-1 text-xs text-slate-400">
          Só aparecem contas vinculadas em Financeiro → Vínculos e ainda sem
          assinatura cadastrada.
        </p>
        <p v-if="suggested" class="mt-2 text-xs text-slate-500">
          Dados sugeridos pela última assinatura do cliente no Stripe. Confira
          antes de continuar.
        </p>
        <p v-else-if="suggested === false" class="mt-2 text-xs text-slate-500">
          Este cliente não tem assinatura no Stripe. Preencha os dados.
        </p>
        <p
          v-if="renewing"
          class="p-3 mt-3 rounded bg-yellow-50 text-xs text-yellow-700"
        >
          O Stripe ainda renova a assinatura deste cliente sozinho. Agende o
          cancelamento no Stripe (no fim do período) antes de cadastrar.
        </p>

        <div class="grid grid-cols-3 gap-3 mt-4">
          <label class="block text-sm text-slate-600">
            Ciclo
            <select
              v-model="billingCycle"
              class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm"
            >
              <option v-for="(label, id) in CYCLES" :key="id" :value="id">
                {{ label }}
              </option>
            </select>
          </label>
          <label class="block text-sm text-slate-600">
            Próximo vencimento
            <input
              v-model="dueOn"
              type="date"
              required
              data-test-id="registration-due-on"
              class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm"
            />
          </label>
          <label class="block text-sm text-slate-600">
            Forma de pagamento
            <select
              v-model="paymentMethod"
              class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm"
            >
              <option v-for="(label, id) in METHODS" :key="id" :value="id">
                {{ label }}
              </option>
            </select>
          </label>
        </div>

        <h3 class="mt-5 text-sm font-medium text-slate-900">
          Plano e adicionais
        </h3>
        <p class="text-xs text-slate-400">
          A renovação usa o preço de tabela atual do ciclo. O preço digitado só
          vale para produto sem preço de tabela no ciclo.
        </p>
        <div
          v-for="(line, index) in lines"
          :key="index"
          class="flex items-end gap-2 mt-2"
        >
          <label class="block grow text-xs text-slate-500">
            Produto
            <select
              v-model="line.productId"
              required
              class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm"
            >
              <option value="" disabled>Escolha o produto</option>
              <option
                v-for="product in products"
                :key="product.id"
                :value="product.id"
              >
                {{ product.name }}
              </option>
            </select>
          </label>
          <label class="block w-20 text-xs text-slate-500">
            Qtd.
            <input
              v-model.number="line.quantity"
              type="number"
              min="1"
              required
              class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm"
            />
          </label>
          <label class="block w-32 text-xs text-slate-500">
            Preço por ciclo (R$)
            <input
              v-model="line.price"
              type="text"
              inputmode="decimal"
              class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm"
            />
          </label>
          <button
            type="button"
            class="px-2 py-1.5 text-xs text-red-600 disabled:opacity-40"
            :disabled="lines.length === 1"
            @click="removeLine(index)"
          >
            Remover
          </button>
        </div>
        <button
          type="button"
          class="mt-2 text-xs text-woot-500"
          @click="addLine"
        >
          + Incluir adicional
        </button>

        <div class="grid grid-cols-3 gap-3 mt-4">
          <label class="block text-sm text-slate-600">
            Valor negociado (R$, opcional)
            <input
              v-model="negotiatedAmount"
              type="text"
              inputmode="decimal"
              class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm"
            />
          </label>
          <label class="block col-span-2 text-sm text-slate-600">
            Motivo do valor negociado
            <input
              v-model="negotiatedReason"
              type="text"
              :required="Boolean(negotiatedAmount)"
              class="mt-1 w-full border border-slate-200 rounded px-2 py-1.5 text-sm"
            />
          </label>
        </div>

        <div class="mt-5 flex justify-end gap-2">
          <button
            type="button"
            class="px-3 py-1.5 rounded border border-slate-200 text-slate-600 text-sm"
            @click="emit('close')"
          >
            Cancelar
          </button>
          <button
            type="submit"
            class="px-3 py-1.5 rounded bg-woot-500 text-white text-sm disabled:opacity-40"
            :disabled="busy || !accountId"
          >
            {{ busy ? 'Aguarde…' : 'Ver resumo' }}
          </button>
        </div>
      </form>

      <div v-else data-test-id="registration-summary">
        <dl class="mt-4 text-sm text-slate-700">
          <div class="flex justify-between py-1">
            <dt class="text-slate-500">Conta</dt>
            <dd>{{ accountName }}</dd>
          </div>
          <div class="flex justify-between py-1">
            <dt class="text-slate-500">Ciclo e forma de pagamento</dt>
            <dd>{{ CYCLES[billingCycle] }} · {{ METHODS[paymentMethod] }}</dd>
          </div>
          <div class="flex justify-between py-1">
            <dt class="text-slate-500">Próximo vencimento</dt>
            <dd>{{ formatDate(dueOn) }} (em {{ preview.days_left }} dias)</dd>
          </div>
          <div
            v-for="(line, index) in preview.lines"
            :key="index"
            class="flex justify-between py-1"
          >
            <dt class="text-slate-500">
              {{ line.name }} × {{ line.quantity }}
            </dt>
            <dd>{{ formatAmount(line.amount) }}</dd>
          </div>
          <div
            class="flex justify-between py-2 mt-1 border-t border-slate-100 font-medium"
          >
            <dt>Valor da renovação</dt>
            <dd>
              {{ formatAmount(preview.total) }}
              <span
                v-if="preview.total !== preview.list_total"
                class="text-xs font-normal text-slate-400"
              >
                (negociado; tabela {{ formatAmount(preview.list_total) }})
              </span>
            </dd>
          </div>
        </dl>
        <p
          v-if="preview.late_notices"
          class="p-3 mt-3 rounded bg-yellow-50 text-xs text-yellow-700"
          data-test-id="registration-late-notices"
        >
          Faltam menos de 15 dias para o vencimento: parte dos avisos ao cliente
          não será enviada.
        </p>
        <p class="mt-3 text-xs text-slate-500">
          Se o cliente ainda não assinou o contrato pela área de contratação,
          ele assina o contrato vigente na página de renovação antes de pagar.
        </p>
        <div class="mt-5 flex justify-end gap-2">
          <button
            type="button"
            class="px-3 py-1.5 rounded border border-slate-200 text-slate-600 text-sm"
            @click="back"
          >
            Voltar
          </button>
          <button
            type="button"
            class="px-3 py-1.5 rounded bg-woot-500 text-white text-sm disabled:opacity-40"
            :disabled="busy"
            data-test-id="registration-confirm"
            @click="confirm"
          >
            {{ busy ? 'Aguarde…' : 'Cadastrar assinatura' }}
          </button>
        </div>
      </div>
    </div>
  </div>
</template>
