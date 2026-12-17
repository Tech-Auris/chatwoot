<script setup>
import { ref, computed, onMounted, watch } from 'vue';
import {
  buildReservationMessage,
  isReservationMessageAvailable,
} from '../../helpers/commercialMessage';

const props = defineProps({
  componentData: {
    type: Object,
    default: () => ({}),
  },
});

// What the proposal is worth to us, as opposed to where ClickUp says the deal
// is. Only a converted proposal is a customer.
const STATUS_LABELS = {
  draft: 'Rascunho',
  reserved: 'Aguarda reserva',
  details_confirmed: 'Reservada',
  signed: 'Termos assinados',
  paid: 'Paga',
  converted: 'Conta criada',
  expired: 'Expirada',
  cancelled: 'Cancelada',
};

const WHATSAPP_KINDS = {
  reservation: 'reserva',
  last_day_reminder: 'lembrete do último dia',
};

const whatsappStatus = whatsapp => {
  const kind = WHATSAPP_KINDS[whatsapp.kind] || whatsapp.kind;
  const at = new Date(whatsapp.at).toLocaleString('pt-BR', {
    day: '2-digit',
    month: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
  });
  return whatsapp.outcome === 'sent'
    ? `WhatsApp: ${kind} enviada ${at}`
    : `WhatsApp: ${kind} falhou ${at}`;
};

const reservations = ref([]);
const statuses = ref([]);
const meta = ref({ current_page: 1, total_pages: 1, total_count: 0 });
// The screen opens showing every proposal; the status and the free-text
// query narrow it down.
const statusFilter = ref('');
const queryFilter = ref('');
// Ganho and perdido are terminal: the deal is closed either way. Hidden by
// default so the screen shows what the team is still working on; a toggle
// brings them back when the seller wants the full history.
const showFinalized = ref(false);
// An expired reservation is a deal whose deadline already passed without
// a signature. Hidden by default for the same reason as the finalized ones
// — the screen opens on what is still moving.
const showExpired = ref(false);
const page = ref(1);
let queryDebounce = null;
const loading = ref(false);
const error = ref(null);
// Which row was copied and what was taken from it, so the feedback lands on the
// button that was actually pressed.
const copied = ref({ id: null, field: null });
const busyId = ref(null);
// Rows the operator opened by clicking on them — the sub-row shows the cart
// lines exactly like the proposal reads them.
const expandedIds = ref(new Set());
const isExpanded = reservation => expandedIds.value.has(reservation.id);
// Contract of a semiannual/annual sale (Super Admin → Commercial → Contrato).
const CONTRACT_LABELS = {
  awaiting_signature: 'Aguardando assinatura do cliente',
  signed: 'Assinado',
  rejected: 'Recusado',
  cancelled: 'Cancelado',
  expired: 'Expirado',
  failed: 'Erro na geração',
};

const contractLabel = contract => {
  if (contract.status === 'signed' && contract.signed_at) {
    return `Assinado ${new Date(contract.signed_at).toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' })}`;
  }
  if (contract.status === 'failed' && contract.auris_signature_failed) {
    return 'Erro na assinatura da Auris';
  }
  return CONTRACT_LABELS[contract.status] || contract.status;
};

const contractClass = contract =>
  ({
    awaiting_signature: 'bg-yellow-100 text-yellow-800',
    signed: 'bg-green-100 text-green-800',
    rejected: 'bg-red-100 text-red-800',
    expired: 'bg-red-100 text-red-800',
    failed: 'bg-red-100 text-red-800',
  })[contract.status] || 'bg-slate-100 text-slate-600';

const toggleExpanded = (reservation, event) => {
  // Clicks that started on a button or a link stay with those controls;
  // only clicks on the row body itself toggle the sub-row.
  if (event?.target?.closest('button, a, input')) return;
  const next = new Set(expandedIds.value);
  if (next.has(reservation.id)) next.delete(reservation.id);
  else next.add(reservation.id);
  expandedIds.value = next;
};
const itemPeriodLabel = item =>
  item.recurring_interval ? 'recorrente' : 'avulso';

const fetchData = async () => {
  loading.value = true;
  error.value = null;
  try {
    const params = new URLSearchParams({ page: page.value });
    if (statusFilter.value) params.set('clickup_status', statusFilter.value);
    if (queryFilter.value.trim()) params.set('q', queryFilter.value.trim());
    if (showFinalized.value) params.set('include_finalized', '1');
    if (showExpired.value) params.set('include_expired', '1');

    const res = await fetch(`${props.componentData.data_url}?${params}`, {
      headers: { Accept: 'application/json' },
      credentials: 'same-origin',
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);

    reservations.value = body.reservations || [];
    statuses.value = body.statuses || [];
    meta.value = body.meta || meta.value;
  } catch (e) {
    error.value = e.message;
  } finally {
    loading.value = false;
  }
};

onMounted(fetchData);

watch(page, fetchData);
watch([statusFilter, showFinalized, showExpired], () => {
  page.value = 1;
  fetchData();
});

// Debounced so the fetch does not fire on every keystroke while the seller
// is still typing the term.
watch(queryFilter, () => {
  if (queryDebounce) clearTimeout(queryDebounce);
  queryDebounce = setTimeout(() => {
    page.value = 1;
    fetchData();
  }, 250);
});

const formatAmount = amount =>
  amount == null
    ? '—'
    : new Intl.NumberFormat('pt-BR', {
        style: 'currency',
        currency: 'BRL',
      }).format(amount / 100);

const formatDate = value =>
  value ? new Date(value).toLocaleDateString('pt-BR') : '—';

// Formata BR: +55 11 91234-5678 (celular) / +55 11 1234-5678 (fixo).
// Se não bater no padrão brasileiro, devolve o que veio pra não
// esconder um número estrangeiro nem mascarar um telefone com formato
// exótico que o vendedor pode precisar ler.
const formatPhone = value => {
  if (!value) return '';
  const digits = value.replace(/\D/g, '');
  const br = digits.match(/^55(\d{2})(\d{4,5})(\d{4})$/);
  if (br) return `+55 ${br[1]} ${br[2]}-${br[3]}`;
  return value;
};

const contactLine = reservation => {
  const showName =
    reservation.contact_name &&
    reservation.contact_name !== reservation.prospect_name;
  const phone = formatPhone(reservation.prospect_phone);
  if (showName && phone) return `${reservation.contact_name} · ${phone}`;
  if (showName) return reservation.contact_name;
  return phone;
};

const statusLabel = status => STATUS_LABELS[status] || status;

const isCancelled = reservation => reservation.status === 'cancelled';
// Won or cancelled: nothing left to chase on the deadline.
const isClosed = reservation => reservation.won || isCancelled(reservation);
const CANCEL_REASONS = {
  manual: 'Cancelada manualmente',
  replaced:
    'Cancelada automaticamente: substituída por uma nova reserva do negócio',
};

// "Perdido" is a ClickUp-side terminal state — the proposal itself doesn't
// carry a `lost` status, so we read it off `clickup_status`. Green scale
// reads as progress toward "ganho": lighter tone for details_confirmed
// (reserved), darker for paid, darkest for the terminal won. Everything
// else stays neutral so the operator's eye lands on the ones moving.
const isLost = reservation =>
  reservation.clickup_status?.toLowerCase() === 'perdido';
const situationClass = reservation => {
  if (isCancelled(reservation)) return 'bg-slate-100 text-slate-500';
  if (isLost(reservation)) return 'bg-red-50 text-red-700';
  if (reservation.won) return 'bg-green-200 text-green-900';
  if (reservation.status === 'paid') return 'bg-green-100 text-green-800';
  if (reservation.status === 'details_confirmed')
    return 'bg-green-50 text-green-600';
  return 'bg-slate-25 text-slate-600';
};
const situationLabel = reservation => {
  if (isCancelled(reservation)) return statusLabel(reservation.status);
  if (isLost(reservation)) return 'Perdido';
  if (reservation.won) return 'Ganho';
  return statusLabel(reservation.status);
};

const isExpiring = reservation =>
  reservation.reservation_active &&
  new Date(reservation.reserved_until) - Date.now() < 3 * 24 * 60 * 60 * 1000;

const deadlineClass = reservation => {
  if (isClosed(reservation)) return 'text-slate-500';
  if (!reservation.reservation_active) return 'text-red-700';
  return isExpiring(reservation) ? 'text-yellow-700' : 'text-slate-700';
};

const expiringCount = computed(
  () => reservations.value.filter(r => !isClosed(r) && isExpiring(r)).length
);

// A sale that is `signed` and never had its money confirmed on the webhook
// needs somebody to click here. AsaaS card/boleto: one click, no modal.
// PIX: modal first so the operator picks whether the money came in through
// Inter (default) or AsaaS — the two places PIX can land.
const pixModal = ref({ open: false, reservation: null });

// Defined before the wrappers below to satisfy no-use-before-define.
const registerPayment = async (reservation, extraBody) => {
  busyId.value = reservation.id;
  error.value = null;
  try {
    const res = await fetch(
      `${props.componentData.reservations_url}/${reservation.id}/register_payment`,
      {
        method: 'POST',
        credentials: 'same-origin',
        headers: {
          Accept: 'application/json',
          'Content-Type': 'application/json',
          'X-CSRF-Token':
            document.querySelector('meta[name="csrf-token"]')?.content ?? '',
        },
        body: JSON.stringify(extraBody || {}),
      }
    );
    const body = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);
    await fetchData();
  } catch (e) {
    error.value = e.message;
  } finally {
    busyId.value = null;
  }
};

const openRegisterPayment = reservation => {
  if (reservation.payment_method === 'pix') {
    pixModal.value = { open: true, reservation };
    return;
  }

  const label = reservation.register_payment_label || 'pagamento';
  if (
    !window.confirm(
      `Registrar ${label} de ${reservation.prospect_name}? Isso cria a conta e a fatura no Stripe.`
    )
  )
    return;

  registerPayment(reservation, {});
};

const confirmPixRegister = paidVia => {
  const reservation = pixModal.value.reservation;
  pixModal.value = { open: false, reservation: null };
  if (reservation) registerPayment(reservation, { paid_via: paidVia });
};

const cancelPixRegister = () => {
  pixModal.value = { open: false, reservation: null };
};

// Boleto e cartão recorrente vêm desligados por default em toda proposta
// nova — o vendedor libera aqui, mesmo padrão de "Dispensar cartão". Após
// liberado, o cliente passa a ver a opção na página pública.
const PAYMENT_OPTION_CONFIRMS = {
  enable_boleto: 'Liberar boleto como forma de pagamento para este cliente?',
  enable_card_recurring:
    'Liberar cartão recorrente como forma de pagamento para este cliente?',
};

const enablePaymentOption = async (reservation, action) => {
  if (!window.confirm(PAYMENT_OPTION_CONFIRMS[action])) return;

  busyId.value = reservation.id;
  error.value = null;
  try {
    const res = await fetch(
      `${props.componentData.reservations_url}/${reservation.id}/${action}`,
      {
        method: 'POST',
        credentials: 'same-origin',
        headers: {
          Accept: 'application/json',
          'X-CSRF-Token':
            document.querySelector('meta[name="csrf-token"]')?.content ?? '',
        },
      }
    );
    const body = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);
    await fetchData();
  } catch (e) {
    error.value = e.message;
  } finally {
    busyId.value = null;
  }
};

const waiveTokenCard = async reservation => {
  if (
    !window.confirm(
      'Dispensar o cartão dos tokens? O consumo passa a ser cobrado por fatura.'
    )
  )
    return;

  busyId.value = reservation.id;
  error.value = null;
  try {
    const res = await fetch(
      `${props.componentData.reservations_url}/${reservation.id}/waive_token_card`,
      {
        method: 'POST',
        credentials: 'same-origin',
        headers: {
          Accept: 'application/json',
          'X-CSRF-Token':
            document.querySelector('meta[name="csrf-token"]')?.content ?? '',
        },
      }
    );
    const body = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);
    await fetchData();
  } catch (e) {
    error.value = e.message;
  } finally {
    busyId.value = null;
  }
};

const cancelReservation = async reservation => {
  if (
    !window.confirm(
      `Cancelar a reserva de ${reservation.prospect_name}? A proposta deixa de aceitar pagamento, o link passa a mostrar "proposta encerrada" e o lembrete de último dia não será enviado. Essa ação não pode ser desfeita.`
    )
  )
    return;

  busyId.value = reservation.id;
  error.value = null;
  try {
    const res = await fetch(
      `${props.componentData.reservations_url}/${reservation.id}/cancel`,
      {
        method: 'POST',
        credentials: 'same-origin',
        headers: {
          Accept: 'application/json',
          'X-CSRF-Token':
            document.querySelector('meta[name="csrf-token"]')?.content ?? '',
        },
      }
    );
    const body = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);
    await fetchData();
  } catch (e) {
    error.value = e.message;
  } finally {
    busyId.value = null;
  }
};

const copy = async (reservation, field, value) => {
  await navigator.clipboard.writeText(value);
  copied.value = { id: reservation.id, field };
  window.setTimeout(() => {
    if (copied.value.id === reservation.id && copied.value.field === field)
      copied.value = { id: null, field: null };
  }, 2000);
};

const wasCopied = (reservation, field) =>
  copied.value.id === reservation.id && copied.value.field === field;

// The expanded row shows the payment-link section only when at least one
// provider (AsaaS / Stripe / Inter) has produced something. Filtering
// here so the block collapses to zero markup on the common case.
const hasPaymentLinks = reservation =>
  Boolean(
    reservation.payment_links &&
      Object.values(reservation.payment_links).some(Boolean)
  );

// Rendering order + labels for each provider slot the sale might have
// produced. Kept next to the filter so a new provider is one entry away.
// `isTxid` on Inter tells the template to skip the anchor (Inter has no
// public cob URL, only the txid the finance team looks up).
const PAYMENT_LINK_ROWS = [
  { key: 'asaas_payment_link', label: 'AsaaS · Link' },
  { key: 'asaas_invoice', label: 'AsaaS · Fatura' },
  { key: 'stripe_dashboard', label: 'Stripe · Fatura' },
  { key: 'inter_pix_txid', label: 'Inter · PIX txid', isTxid: true },
];

const paymentLinkRows = reservation =>
  PAYMENT_LINK_ROWS.map(row => ({
    ...row,
    value: reservation.payment_links?.[row.key],
  })).filter(row => row.value);

// Lightweight clipboard for the payment-link buttons — no toast so the
// row stays quiet; the operator sees the URL selected in the address bar
// when they paste.
const copyLink = value => {
  if (!value) return;
  navigator.clipboard?.writeText(value);
};

// Reuses the shared builder so the wording is the same as the Quotes
// screen; disabled when no reservation date is set — the message has
// a "reservada até X" sentence that only reads right with an X.
const reservationMessage = reservation => buildReservationMessage(reservation);
const canCopyMessage = reservation =>
  isReservationMessageAvailable(reservation);

// "Vencida" here means the deadline passed AND the deal has not been won yet
// — a won deal is closed either way, no renewal to offer.
const isExpired = reservation =>
  !isClosed(reservation) &&
  reservation.reserved_until &&
  !reservation.reservation_active;

const tomorrowIso = () => {
  const d = new Date();
  d.setDate(d.getDate() + 1);
  const yyyy = d.getFullYear();
  const mm = String(d.getMonth() + 1).padStart(2, '0');
  const dd = String(d.getDate()).padStart(2, '0');
  return `${yyyy}-${mm}-${dd}`;
};

const renewTarget = ref(null);
const renewDate = ref(tomorrowIso());
const renewing = ref(false);

const openRenew = reservation => {
  renewTarget.value = reservation;
  renewDate.value = tomorrowIso();
  error.value = null;
};

const closeRenew = () => {
  renewTarget.value = null;
};

const submitRenew = async () => {
  if (!renewTarget.value || !renewDate.value) return;

  renewing.value = true;
  error.value = null;
  try {
    const res = await fetch(
      `${props.componentData.quotes_url}/${renewTarget.value.id}/reserve`,
      {
        method: 'POST',
        credentials: 'same-origin',
        headers: {
          Accept: 'application/json',
          'Content-Type': 'application/json',
          'X-CSRF-Token':
            document.querySelector('meta[name="csrf-token"]')?.content ?? '',
        },
        body: JSON.stringify({ reserved_until: renewDate.value }),
      }
    );
    const body = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);
    closeRenew();
    await fetchData();
  } catch (e) {
    error.value = e.message;
  } finally {
    renewing.value = false;
  }
};
</script>

<template>
  <div class="px-8 pt-7 pb-8">
    <div class="mb-6">
      <h1 class="font-display text-2xl font-semibold text-n-slate-12">
        Reservas
      </h1>
      <p class="text-sm text-slate-500 mt-1">
        Propostas enviadas e o prazo de cada reserva. O status e o vencimento
        vêm do ClickUp e são atualizados a cada abertura desta tela.
      </p>
    </div>

    <div
      v-if="!componentData.clickup_configured"
      class="p-4 rounded border border-yellow-100 bg-yellow-50 text-sm text-yellow-700"
    >
      ClickUp ainda não configurado. Informe o token e a lista do pipeline em
      <a :href="componentData.settings_url" class="underline">
        Settings → ClickUp
      </a>
      para o status e o vencimento ficarem em dia.
    </div>

    <div class="flex flex-wrap items-center gap-3 mb-4">
      <input
        v-model="queryFilter"
        type="text"
        placeholder="Buscar por nome, clínica, e-mail ou telefone…"
        class="text-sm border border-slate-200 rounded px-3 py-1.5 w-96 focus:border-n-ring focus:outline-none"
      />
      <label class="text-sm text-slate-500">Status no ClickUp</label>
      <select
        v-model="statusFilter"
        class="text-sm border border-slate-200 rounded px-2 py-1 w-44"
      >
        <option value="">Todos</option>
        <option v-for="status in statuses" :key="status" :value="status">
          {{ status }}
        </option>
      </select>
      <label class="text-sm text-slate-600 flex items-center gap-1.5">
        <input v-model="showFinalized" type="checkbox" />
        Mostrar finalizadas
      </label>
      <label class="text-sm text-slate-600 flex items-center gap-1.5">
        <input v-model="showExpired" type="checkbox" />
        Mostrar vencidas
      </label>
      <span class="text-sm text-slate-400">
        {{ meta.total_count }} proposta(s)
      </span>
      <span v-if="expiringCount" class="ml-auto text-xs text-yellow-700">
        {{ expiringCount }} reserva(s) vencendo em até 3 dias
      </span>
    </div>

    <div v-if="error" class="p-3 mb-4 rounded bg-red-50 text-sm text-red-700">
      {{ error }}
    </div>

    <p v-if="loading" class="text-sm text-slate-500">Carregando…</p>

    <table v-else class="w-full text-sm">
      <thead>
        <tr class="text-left text-slate-500 border-b border-slate-100">
          <th class="py-2">Cliente</th>
          <th class="py-2">Vendedor</th>
          <th class="py-2 whitespace-nowrap">Status Ck</th>
          <th class="py-2">Situação</th>
          <th class="py-2">Contrato</th>
          <th class="py-2 text-right whitespace-nowrap">Valor</th>
          <th class="py-2 text-right">Reserva até</th>
          <th class="py-2">Tokens</th>
          <th class="py-2">Envio ao cliente</th>
        </tr>
      </thead>
      <tbody>
        <template v-for="reservation in reservations" :key="reservation.id">
          <tr
            class="border-b border-slate-50 cursor-pointer hover:bg-slate-50"
            @click="toggleExpanded(reservation, $event)"
          >
            <td class="py-3">
              <div class="text-slate-900">{{ reservation.prospect_name }}</div>
              <!-- "quem falou · com que telefone" numa varredura só. O
                   nome do contato só entra quando difere de prospect_name
                   pra não repetir a mesma coisa duas vezes; o telefone só
                   entra quando existe. Ambos são calculados em
                   `contactLine` pra não brigar com o formatador de HTML. -->
              <div
                v-if="contactLine(reservation)"
                class="text-xs text-slate-400 mt-1 whitespace-nowrap"
              >
                {{ contactLine(reservation) }}
              </div>
            </td>

            <td class="py-3 text-slate-700">
              {{ reservation.seller_name || '—' }}
            </td>

            <td class="py-3 whitespace-nowrap">
              <a
                :href="reservation.clickup_url"
                target="_blank"
                rel="noopener noreferrer"
                class="text-n-brand underline"
              >
                {{ reservation.clickup_status || 'Sem status' }}
              </a>
            </td>

            <td class="py-3">
              <span
                class="px-2 py-0.5 rounded text-xs"
                :class="situationClass(reservation)"
              >
                {{ situationLabel(reservation) }}
              </span>
              <div
                v-if="CANCEL_REASONS[reservation.cancel_reason]"
                class="mt-1 text-xs leading-tight text-slate-500"
              >
                {{ CANCEL_REASONS[reservation.cancel_reason] }}
              </div>
              <!-- A sale that never had its money confirmed on the webhook
                 (PIX, AsaaS card or AsaaS boleto) needs somebody to click
                 here. One click creates the Stripe customer + invoice and
                 the AurisChat account. PIX opens a small modal first to
                 pick where the transfer came in. The wrapping <div> keeps
                 the button on its own line under the situation pill; the
                 `reset-base` opts out of the admin's default filled-blue
                 button styling so the inline utility classes take. -->
              <div
                v-if="reservation.awaiting_manual_payment_confirmation"
                class="mt-1"
              >
                <button
                  type="button"
                  class="reset-base px-2 py-1 rounded border border-green-200 text-green-700 text-xs leading-tight whitespace-nowrap bg-white hover:bg-green-50 disabled:opacity-40"
                  :disabled="busyId === reservation.id"
                  title="Confirma o pagamento, cria o cliente e a fatura no Stripe, e converte a proposta em conta."
                  @click="openRegisterPayment(reservation)"
                >
                  Registrar pagamento · {{ reservation.register_payment_label }}
                </button>
              </div>
              <div
                v-if="reservation.payment_label"
                class="mt-1 text-xs text-slate-500 whitespace-nowrap"
              >
                {{ reservation.payment_label }}
              </div>
              <!-- Liberação pré-venda de boleto e cartão recorrente — só
                   aparece quando o plano suporta (semestral/anual), a
                   reserva ainda vale e a venda não está aguardando
                   confirmação nem virou Ganho. Os dois são independentes;
                   após liberar, o cliente passa a ver a opção na página
                   pública. -->
              <div
                v-if="
                  !reservation.won &&
                  reservation.boleto_eligible_for_plan &&
                  reservation.reservation_active &&
                  !reservation.awaiting_manual_payment_confirmation
                "
                class="mt-1 flex flex-wrap items-center gap-1"
              >
                <span
                  v-if="reservation.boleto_enabled"
                  class="text-xs text-slate-500"
                >
                  Boleto liberado
                </span>
                <button
                  v-else
                  type="button"
                  class="reset-base px-2 py-1 rounded border border-n-brand/30 text-n-brand text-xs leading-tight whitespace-nowrap bg-white hover:bg-n-brand/5 disabled:opacity-40"
                  :disabled="busyId === reservation.id"
                  title="Libera boleto como forma de pagamento para este cliente na página pública."
                  @click="enablePaymentOption(reservation, 'enable_boleto')"
                >
                  Liberar boleto
                </button>
                <span
                  v-if="reservation.card_recurring_enabled"
                  class="text-xs text-slate-500"
                >
                  Cartão recorrente liberado
                </span>
                <button
                  v-else
                  type="button"
                  class="reset-base px-2 py-1 rounded border border-n-brand/30 text-n-brand text-xs leading-tight whitespace-nowrap bg-white hover:bg-n-brand/5 disabled:opacity-40"
                  :disabled="busyId === reservation.id"
                  title="Libera o cartão recorrente (uma cobrança por mês no Stripe) como forma de pagamento para este cliente na página pública."
                  @click="
                    enablePaymentOption(reservation, 'enable_card_recurring')
                  "
                >
                  Liberar cartão recorrente
                </button>
              </div>
            </td>

            <td class="py-3">
              <template v-if="reservation.contract">
                <span
                  class="px-2 py-0.5 rounded text-xs whitespace-nowrap"
                  :class="contractClass(reservation.contract)"
                  :title="reservation.contract.error_message || ''"
                >
                  {{ contractLabel(reservation.contract) }}
                </span>
                <a
                  v-if="reservation.contract.signing_url"
                  :href="reservation.contract.signing_url"
                  target="_blank"
                  rel="noopener noreferrer"
                  class="block mt-1 text-xs text-n-brand underline"
                >
                  Abrir
                </a>
              </template>
              <span
                v-else-if="reservation.contract_required"
                class="px-2 py-0.5 rounded text-xs bg-slate-100 text-slate-600 whitespace-nowrap"
              >
                Não gerado
              </span>
              <span v-else class="text-xs text-slate-400">—</span>
            </td>

            <td class="py-3 text-right text-slate-700 whitespace-nowrap">
              {{ formatAmount(reservation.total_amount) }}
            </td>

            <td class="py-3 text-right" :class="deadlineClass(reservation)">
              {{ formatDate(reservation.reserved_until) }}
              <div
                v-if="!reservation.won && !reservation.reservation_active"
                class="text-xs mt-1"
              >
                Reserva vencida
              </div>
            </td>

            <td class="py-3">
              <span
                v-if="reservation.token_card_saved"
                class="text-xs text-slate-500"
              >
                Cartão cadastrado
              </span>
              <span
                v-else-if="reservation.token_card_waived"
                class="text-xs text-slate-500"
              >
                Cobrança por fatura
              </span>
              <button
                v-else
                type="button"
                class="reset-base px-2 py-1 rounded border border-n-brand/30 text-n-brand text-xs leading-tight whitespace-nowrap bg-white hover:bg-n-brand/5 disabled:opacity-40"
                :disabled="busyId === reservation.id"
                title="Para quem pagou por PIX e não tem cartão. O consumo passa a ser cobrado por fatura."
                @click="waiveTokenCard(reservation)"
              >
                Dispensar cartão
              </button>
            </td>

            <td class="py-3">
              <div class="flex gap-1.5">
                <!-- Same composed WhatsApp message the Quotes screen offers,
                   so a seller who needs to re-send the reservation link
                   pastes exactly the copy the team agreed on. Disabled
                   when there is no `reserved_until` yet — the message
                   has a "até X" sentence that only reads right with an X. -->
                <button
                  v-if="!isCancelled(reservation)"
                  type="button"
                  class="reset-base px-2 py-1 rounded border border-n-brand/30 text-n-brand text-xs leading-tight whitespace-nowrap bg-white hover:bg-n-brand/5 disabled:opacity-40 disabled:cursor-not-allowed"
                  :disabled="!canCopyMessage(reservation)"
                  :title="
                    canCopyMessage(reservation)
                      ? ''
                      : 'Reserve a proposta para gerar a mensagem.'
                  "
                  @click="
                    copy(
                      reservation,
                      'message',
                      reservationMessage(reservation)
                    )
                  "
                >
                  {{
                    wasCopied(reservation, 'message') ? 'Copiada!' : 'Mensagem'
                  }}
                </button>
                <button
                  type="button"
                  class="reset-base px-2 py-1 rounded border border-n-brand/30 text-n-brand text-xs leading-tight whitespace-nowrap bg-white hover:bg-n-brand/5"
                  @click="copy(reservation, 'link', reservation.public_url)"
                >
                  {{ wasCopied(reservation, 'link') ? 'Copiado!' : 'Link' }}
                </button>
                <button
                  type="button"
                  class="reset-base px-2 py-1 rounded border border-n-brand/30 text-n-brand text-xs leading-tight whitespace-nowrap bg-white hover:bg-n-brand/5"
                  :title="`Código de acesso: ${reservation.access_code}`"
                  @click="copy(reservation, 'code', reservation.access_code)"
                >
                  {{
                    wasCopied(reservation, 'code')
                      ? 'Copiado!'
                      : reservation.access_code
                  }}
                </button>
                <!-- Only appears on a past-deadline reservation. Opens a modal
                   with a new deadline; posts to the same reserve endpoint
                   the wizard uses (Sales::ReserveQuoteService handles both
                   first-reserve and renewal). -->
                <button
                  v-if="isExpired(reservation)"
                  type="button"
                  class="reset-base px-2 py-1 rounded border border-n-brand/30 text-n-brand text-xs leading-tight whitespace-nowrap bg-white hover:bg-n-brand/5"
                  @click="openRenew(reservation)"
                >
                  Renovar
                </button>
                <button
                  v-if="reservation.cancellable"
                  type="button"
                  class="reset-base px-2 py-1 rounded border border-red-200 text-red-600 text-xs leading-tight whitespace-nowrap bg-white hover:bg-red-50 disabled:opacity-40 disabled:cursor-not-allowed"
                  :disabled="busyId === reservation.id"
                  @click="cancelReservation(reservation)"
                >
                  Cancelar
                </button>
              </div>
              <!-- Last WhatsApp message the lead got from the seller's number
                   (reservation link or last-day reminder), or why it failed. -->
              <div
                v-if="reservation.whatsapp"
                class="mt-1 text-xs leading-tight"
                :class="
                  reservation.whatsapp.outcome === 'sent'
                    ? 'text-green-700'
                    : 'text-red-600'
                "
                :title="reservation.whatsapp.error || ''"
              >
                {{ whatsappStatus(reservation.whatsapp) }}
              </div>
            </td>
          </tr>

          <tr
            v-if="isExpanded(reservation)"
            class="bg-slate-50 border-b border-slate-100"
          >
            <td colspan="9" class="px-4 py-3">
              <div
                class="text-[10px] uppercase tracking-wide text-slate-500 mb-2"
              >
                Itens contratados
              </div>
              <ul v-if="reservation.items?.length" class="space-y-1 text-sm">
                <li
                  v-for="item in reservation.items"
                  :key="item.id"
                  class="flex justify-between text-slate-700"
                >
                  <span>
                    {{ item.name }}
                    <span v-if="item.quantity > 1" class="text-slate-400">
                      × {{ item.quantity }}
                    </span>
                    <span class="text-slate-400 ml-1">
                      ({{ itemPeriodLabel(item) }})
                    </span>
                  </span>
                  <span class="text-slate-700 whitespace-nowrap ml-4">
                    {{ formatAmount(item.total_amount) }}
                  </span>
                </li>
              </ul>
              <p v-else class="text-xs text-slate-400">
                Nenhum item na proposta.
              </p>
              <div
                class="mt-3 pt-2 border-t border-slate-200 text-xs flex justify-between text-slate-500"
              >
                <span>Subtotal</span>
                <span class="whitespace-nowrap">
                  {{ formatAmount(reservation.subtotal_amount) }}
                </span>
              </div>
              <div
                v-if="reservation.discount_amount > 0"
                class="mt-1 text-xs flex justify-between text-green-700"
              >
                <span>
                  Desconto{{
                    reservation.discount_summary
                      ? ` (${reservation.discount_summary})`
                      : ''
                  }}
                </span>
                <span class="whitespace-nowrap ml-4">
                  − {{ formatAmount(reservation.discount_amount) }}
                </span>
              </div>
              <div
                class="mt-1 text-sm font-medium flex justify-between text-slate-900"
              >
                <span>Total</span>
                <span class="whitespace-nowrap">
                  {{ formatAmount(reservation.total_amount) }}
                </span>
              </div>

              <div
                v-if="hasPaymentLinks(reservation)"
                class="mt-4 pt-3 border-t border-slate-200"
              >
                <div
                  class="text-[10px] uppercase tracking-wide text-slate-500 mb-2"
                >
                  Links de pagamento
                </div>
                <ul class="space-y-1 text-xs">
                  <li
                    v-for="row in paymentLinkRows(reservation)"
                    :key="row.key"
                    class="flex items-center gap-2"
                  >
                    <span class="text-slate-500 w-32">{{ row.label }}</span>
                    <a
                      v-if="!row.isTxid"
                      :href="row.value"
                      target="_blank"
                      rel="noopener noreferrer"
                      class="text-n-brand underline truncate max-w-md"
                    >
                      {{ row.value }}
                    </a>
                    <span
                      v-else
                      class="text-slate-700 font-mono truncate max-w-md"
                    >
                      {{ row.value }}
                    </span>
                    <button
                      type="button"
                      class="reset-base bg-transparent border-0 p-0 text-n-brand hover:text-n-brand"
                      title="Copiar"
                      @click.stop="copyLink(row.value)"
                    >
                      <svg
                        width="14"
                        height="14"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        stroke-width="2"
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        aria-hidden="true"
                      >
                        <rect
                          x="9"
                          y="9"
                          width="13"
                          height="13"
                          rx="2"
                          ry="2"
                        />
                        <path
                          d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"
                        />
                      </svg>
                    </button>
                  </li>
                </ul>
              </div>
            </td>
          </tr>
        </template>

        <tr v-if="!reservations.length">
          <td colspan="9" class="py-6 text-center text-slate-400">
            {{
              statusFilter
                ? 'Nenhuma proposta com este status.'
                : 'Nenhuma proposta enviada ainda.'
            }}
          </td>
        </tr>
      </tbody>
    </table>

    <div
      v-if="meta.total_pages > 1"
      class="flex items-center justify-end gap-3 mt-4 text-sm"
    >
      <button
        type="button"
        class="reset-base px-2 py-1 rounded border border-slate-200 text-slate-600 bg-white hover:bg-slate-50 disabled:opacity-40"
        :disabled="page <= 1"
        @click="page -= 1"
      >
        Anterior
      </button>
      <span class="text-slate-500">
        {{ meta.current_page }} / {{ meta.total_pages }}
      </span>
      <button
        type="button"
        class="reset-base px-2 py-1 rounded border border-slate-200 text-slate-600 bg-white hover:bg-slate-50 disabled:opacity-40"
        :disabled="page >= meta.total_pages"
        @click="page += 1"
      >
        Próxima
      </button>
    </div>

    <!-- Renew modal: the reserve endpoint (Sales::ReserveQuoteService) handles
         both first-reserve and re-reserve, so all this needs is a new date. -->
    <div
      v-if="renewTarget"
      class="fixed inset-0 z-50 flex items-center justify-center bg-slate-900/40 p-4"
      @click.self="closeRenew"
    >
      <div class="bg-white rounded shadow-lg w-full max-w-sm p-5">
        <h2 class="text-base font-medium text-slate-900">
          Renovar reserva de {{ renewTarget.prospect_name }}
        </h2>
        <p class="text-sm text-slate-500 mt-1">
          Informe a nova data de vencimento da reserva.
        </p>

        <label class="block mt-4 text-sm text-slate-600">
          Reservar até
          <input
            v-model="renewDate"
            type="date"
            class="mt-1 block w-full text-sm border border-slate-200 rounded px-2 py-1.5 focus:border-n-ring focus:outline-none"
            :min="tomorrowIso()"
          />
        </label>

        <div class="flex justify-end gap-2 mt-5">
          <button
            type="button"
            class="reset-base px-3 py-1.5 text-sm rounded border border-slate-200 text-slate-600 bg-white hover:bg-slate-50"
            :disabled="renewing"
            @click="closeRenew"
          >
            Cancelar
          </button>
          <button
            type="button"
            class="px-3 py-1.5 text-sm rounded bg-n-brand text-n-primary-fg disabled:opacity-40"
            :disabled="renewing || !renewDate"
            @click="submitRenew"
          >
            {{ renewing ? 'Renovando…' : 'Renovar' }}
          </button>
        </div>
      </div>
    </div>

    <div
      v-if="pixModal.open"
      class="fixed inset-0 z-50 flex items-center justify-center bg-black/40"
      @click.self="cancelPixRegister"
    >
      <div class="bg-white rounded-lg shadow-lg w-80 p-5">
        <h3 class="text-base font-medium text-slate-900 mb-1">
          Registrar pagamento PIX
        </h3>
        <p class="text-sm text-slate-600 mb-4">Onde o dinheiro caiu?</p>
        <div class="flex flex-col gap-2">
          <button
            type="button"
            class="w-full px-3 py-2 text-sm rounded bg-n-brand text-n-primary-fg hover:shadow-btn-live"
            @click="confirmPixRegister('inter')"
          >
            Banco Inter
          </button>
          <button
            type="button"
            class="reset-base justify-center w-full px-3 py-2 text-sm rounded border border-slate-200 text-slate-700 bg-white hover:bg-slate-50"
            @click="confirmPixRegister('asaas')"
          >
            AsaaS
          </button>
          <button
            type="button"
            class="reset-base justify-center w-full px-3 py-2 text-xs bg-transparent text-slate-500 hover:text-slate-700"
            @click="cancelPixRegister"
          >
            Cancelar
          </button>
        </div>
      </div>
    </div>
  </div>
</template>
