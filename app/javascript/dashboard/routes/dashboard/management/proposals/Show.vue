<script setup>
import { ref, computed, watch, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { format, parseISO, addDays } from 'date-fns';
import { debounce } from '@chatwoot/utils';
import { useAlert } from 'dashboard/composables';
import { useAccount } from 'dashboard/composables/useAccount';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import QuotesAPI from 'dashboard/api/quotes';
import PatientsAPI from 'dashboard/api/patients';
import ClinicUnitsAPI from 'dashboard/api/clinicUnits';
import ClinicUnitRecordsAPI from 'dashboard/api/clinicUnitRecords';
import ProfessionalsAPI from 'dashboard/api/professionals';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import LockedFeaturePreview from 'dashboard/components-next/prontuario/LockedFeaturePreview.vue';
import { calculateProposal, formatCents, STATUS_CLASSES } from './proposalMath';

// One proposal of Propostas (Padrão plan): the editor (patient, unit,
// professional, validity, items with the suggested price, discount and payment
// condition), the actions of its status and its history. `new` starts one,
// with `patient_id` and `conversation_id` from the conversation panel.
const EDITABLE = ['draft', 'sent', 'viewed', 'awaiting_financing'];
const SENDABLE = ['draft', 'sent', 'viewed'];
const METHODS = ['pix', 'card', 'boleto', 'cash'];

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const { accountScopedRoute } = useAccount();
const { isFree } = useErpPlan();

const quote = ref(null);
const loading = ref(false);
const saving = ref(false);
const acting = ref(false);
const cannotSend = ref(false);
const units = ref([]);
const professionals = ref([]);
const procedures = ref([]);
const patient = ref(null);
const patientQuery = ref('');
const patientResults = ref([]);
const form = ref({});

const isNew = computed(() => route.params.quoteId === 'new');
const status = computed(() => quote.value?.status || 'draft');
const editable = computed(() => EDITABLE.includes(status.value));
const totals = computed(() =>
  calculateProposal({
    items: form.value.items.map(item => ({
      quantity: item.quantity,
      unit_amount_cents: Number(item.unit_amount) * 100,
    })),
    discountKind: form.value.discount_kind,
    discountPercent: form.value.discount_value,
    discountCents: Number(form.value.discount_value) * 100,
    installmentsCount: form.value.installments_count,
  })
);
const canSave = computed(
  () =>
    patient.value &&
    form.value.clinic_unit_id &&
    form.value.valid_until &&
    form.value.items.some(item => item.name || item.clinic_procedure_id)
);

const blankItem = () => ({
  id: null,
  clinic_procedure_id: '',
  name: '',
  quantity: 1,
  unit_amount: 0,
});

const fillForm = data => {
  form.value = {
    clinic_unit_id: data?.clinic_unit_id ? String(data.clinic_unit_id) : '',
    professional_id: data?.professional_id ? String(data.professional_id) : '',
    conversation_id: data?.conversation_id || route.query.conversation_id,
    valid_until:
      data?.valid_until || format(addDays(new Date(), 15), 'yyyy-MM-dd'),
    discount_kind: data?.discount_kind || 'amount',
    discount_value:
      data?.discount_kind === 'percent'
        ? Number(data.discount_percent)
        : (data?.discount_cents || 0) / 100,
    installments_count: data?.installments_count || 1,
    suggested_method: data?.suggested_method || '',
    notes: data?.notes || '',
    items: data?.items?.length
      ? data.items.map(item => ({
          id: item.id,
          clinic_procedure_id: item.clinic_procedure_id
            ? String(item.clinic_procedure_id)
            : '',
          name: item.name,
          quantity: item.quantity,
          unit_amount: item.unit_amount_cents / 100,
        }))
      : [blankItem()],
    removedIds: [],
  };
};
fillForm(null);

const loadUnitRecords = async () => {
  procedures.value = [];
  professionals.value = [];
  const unitId = form.value.clinic_unit_id;
  if (!unitId) return;
  const [procedureList, professionalList] = await Promise.all([
    ClinicUnitRecordsAPI.list(unitId, 'procedures'),
    ProfessionalsAPI.getForUnit(unitId),
  ]);
  procedures.value = procedureList.data.payload.filter(item => item.active);
  professionals.value = professionalList.data.payload.filter(
    item => item.active
  );
};
watch(() => form.value.clinic_unit_id, loadUnitRecords);

const load = async () => {
  if (isFree.value) return;
  loading.value = true;
  try {
    const { data: unitData } = await ClinicUnitsAPI.get();
    units.value = unitData.payload.filter(unit => unit.active !== false);
    if (isNew.value) {
      quote.value = null;
      fillForm(null);
      if (units.value.length === 1)
        form.value.clinic_unit_id = String(units.value[0].id);
      if (route.query.patient_id) {
        const { data } = await PatientsAPI.show(route.query.patient_id);
        patient.value = data.payload;
      }
    } else {
      const { data } = await QuotesAPI.show(route.params.quoteId);
      quote.value = data.payload;
      patient.value = data.payload.patient;
      fillForm(data.payload);
    }
  } finally {
    loading.value = false;
  }
};
onMounted(load);
watch(() => route.params.quoteId, load);

const searchPatients = debounce(async () => {
  const query = patientQuery.value.trim();
  if (query.length < 2) {
    patientResults.value = [];
    return;
  }
  const { data } = await PatientsAPI.list({ q: query, per_page: 8 });
  patientResults.value = data.payload;
}, 300);
watch(patientQuery, searchPatients);

const choosePatient = item => {
  patient.value = item;
  patientResults.value = [];
  patientQuery.value = '';
};

// The suggested price: the professional's own when one is chosen, else the
// procedure's base price. Editable afterwards.
const applySuggestedPrice = async item => {
  const procedure = procedures.value.find(
    p => String(p.id) === String(item.clinic_procedure_id)
  );
  if (!procedure) return;
  item.name = procedure.name;
  const { data } = await QuotesAPI.suggestedPrice({
    clinic_procedure_id: procedure.id,
    professional_id: form.value.professional_id || undefined,
  });
  item.unit_amount = (data.payload.amount_cents || 0) / 100;
};

const addItem = () => form.value.items.push(blankItem());
const removeItem = index => {
  const [item] = form.value.items.splice(index, 1);
  if (item.id) form.value.removedIds.push(item.id);
};

const payload = () => {
  const data = form.value;
  return {
    patient_id: patient.value.id,
    clinic_unit_id: data.clinic_unit_id,
    professional_id: data.professional_id || null,
    conversation_id: data.conversation_id || null,
    valid_until: data.valid_until,
    discount_kind: data.discount_kind,
    discount_percent:
      data.discount_kind === 'percent' ? Number(data.discount_value) : null,
    discount_cents:
      data.discount_kind === 'amount'
        ? Math.round(Number(data.discount_value) * 100)
        : 0,
    installments_count: data.installments_count,
    suggested_method: data.suggested_method || null,
    notes: data.notes,
    items_attributes: [
      ...data.items.map(item => ({
        id: item.id || undefined,
        clinic_procedure_id: item.clinic_procedure_id || null,
        name: item.name,
        quantity: Number(item.quantity),
        unit_amount_cents: Math.round(Number(item.unit_amount) * 100),
      })),
      ...data.removedIds.map(id => ({ id, _destroy: true })),
    ],
  };
};

const errorMessage = (e, fallback) =>
  e.response?.data?.error || e.response?.data?.message || fallback;

const save = async () => {
  saving.value = true;
  try {
    const { data } = isNew.value
      ? await QuotesAPI.create(payload())
      : await QuotesAPI.update(quote.value.id, payload());
    useAlert(t('PROPOSALS.FORM.SAVED'));
    if (isNew.value) {
      router.replace(
        accountScopedRoute('management_proposal_show', {
          quoteId: data.payload.id,
        })
      );
    } else {
      quote.value = data.payload;
      fillForm(data.payload);
    }
  } catch (e) {
    useAlert(errorMessage(e, t('PROPOSALS.FORM.ERROR')));
  } finally {
    saving.value = false;
  }
};

const runAction = async request => {
  acting.value = true;
  try {
    const { data } = await request();
    quote.value = data.payload;
    useAlert(t('PROPOSALS.ACTIONS.DONE'));
  } catch (e) {
    useAlert(errorMessage(e, t('PROPOSALS.ACTIONS.ERROR')));
    return e;
  } finally {
    acting.value = false;
  }
  return null;
};

// Outside the 24h window (or with no conversation) the button turns into
// "Copiar link".
const send = async () => {
  const error = await runAction(() =>
    QuotesAPI.send(quote.value.id, {
      conversation_id: form.value.conversation_id || undefined,
    })
  );
  if (error?.response?.data?.public_url) cannotSend.value = true;
};

const copyLink = async () => {
  await copyTextToClipboard(quote.value.public_url);
  useAlert(t('PROPOSALS.ACTIONS.LINK_COPIED'));
  if (SENDABLE.includes(status.value))
    await runAction(() => QuotesAPI.send(quote.value.id, { copy_link: true }));
};

const act = action => runAction(() => QuotesAPI.act(quote.value.id, action));

const destroy = async () => {
  await QuotesAPI.delete(quote.value.id);
  router.push(accountScopedRoute('management_proposals'));
};

const actions = computed(() => {
  const list = [];
  if (['draft', 'sent', 'viewed', 'awaiting_financing'].includes(status.value))
    list.push(['approve', 'APPROVE'], ['reject', 'REJECT']);
  if (['sent', 'viewed'].includes(status.value))
    list.push(['mark_financing', 'MARK_FINANCING']);
  if (status.value === 'approved') list.push(['execute', 'EXECUTE']);
  return list;
});

const when = iso => format(parseISO(iso), 'dd/MM/yyyy HH:mm');

const SELECT_CLASS =
  '!mb-0 w-full h-10 px-3 text-sm rounded-lg bg-n-alpha-black2 outline outline-1 outline-n-weak text-n-slate-12 focus:outline-n-brand disabled:opacity-60';
const LABEL_CLASS = 'mb-1 text-sm font-medium text-n-slate-12';
</script>

<template>
  <LockedFeaturePreview v-if="isFree" screen="proposals" />
  <div v-else class="flex flex-col w-full h-full overflow-y-auto bg-n-solid-1">
    <div class="px-6 pt-5 pb-4 border-b border-n-weak">
      <router-link
        :to="accountScopedRoute('management_proposals')"
        class="text-sm text-n-slate-11 hover:underline"
      >
        {{ t('PROPOSALS.FORM.BACK') }}
      </router-link>
      <div class="flex flex-wrap items-center gap-2 mt-1">
        <h1 class="m-0 text-2xl font-semibold text-n-slate-12">
          {{ quote ? quote.display_number : t('PROPOSALS.FORM.NEW_TITLE') }}
        </h1>
        <span
          v-if="quote"
          class="px-2 text-xs leading-5 rounded"
          :class="STATUS_CLASSES[quote.status]"
        >
          {{ t(`PROPOSALS.STATUS.${quote.status}`) }}
        </span>
      </div>
    </div>

    <Spinner v-if="loading" class="self-center mt-6" />
    <div v-else class="flex flex-wrap gap-6 px-6 py-4">
      <div class="flex flex-col flex-1 gap-4 min-w-[20rem]">
        <div>
          <p :class="LABEL_CLASS">{{ t('PROPOSALS.FORM.PATIENT') }}</p>
          <div
            v-if="patient"
            class="flex items-center justify-between gap-2 px-3 py-2 rounded-lg bg-n-alpha-1"
          >
            <span class="text-sm text-n-slate-12">
              {{ patient.full_name }}
            </span>
            <Button
              v-if="isNew"
              :label="t('PROPOSALS.FORM.CHANGE')"
              variant="link"
              size="sm"
              @click="patient = null"
            />
          </div>
          <template v-else>
            <Input
              v-model="patientQuery"
              :placeholder="t('PROPOSALS.FORM.PATIENT_SEARCH')"
            />
            <ul
              v-if="patientResults.length"
              class="p-1 mt-1 mb-0 list-none border rounded-lg border-n-weak"
            >
              <li v-for="item in patientResults" :key="item.id">
                <button
                  type="button"
                  class="w-full px-2 py-1.5 text-sm text-left rounded-md hover:bg-n-alpha-2 text-n-slate-12"
                  @click="choosePatient(item)"
                >
                  {{ item.full_name }}
                  <span class="text-n-slate-11">{{ item.phone_number }}</span>
                </button>
              </li>
            </ul>
          </template>
        </div>

        <div class="grid grid-cols-3 gap-3">
          <label>
            <p :class="LABEL_CLASS">{{ t('PROPOSALS.FORM.UNIT') }}</p>
            <select
              v-model="form.clinic_unit_id"
              :class="SELECT_CLASS"
              :disabled="!isNew"
            >
              <option value="" disabled>
                {{ t('PROPOSALS.FORM.CHOOSE') }}
              </option>
              <option
                v-for="item in units"
                :key="item.id"
                :value="String(item.id)"
              >
                {{ item.name }}
              </option>
            </select>
          </label>
          <label>
            <p :class="LABEL_CLASS">{{ t('PROPOSALS.FORM.PROFESSIONAL') }}</p>
            <select
              v-model="form.professional_id"
              :class="SELECT_CLASS"
              :disabled="!editable"
            >
              <option value="">{{ t('PROPOSALS.FORM.NO_PROFESSIONAL') }}</option>
              <option
                v-for="item in professionals"
                :key="item.id"
                :value="String(item.id)"
              >
                {{ item.name }}
              </option>
            </select>
          </label>
          <Input
            v-model="form.valid_until"
            type="date"
            :label="t('PROPOSALS.FORM.VALID_UNTIL')"
            :disabled="!editable"
          />
        </div>

        <div>
          <p :class="LABEL_CLASS">{{ t('PROPOSALS.FORM.ITEMS') }}</p>
          <div class="flex flex-col gap-2">
            <div
              class="grid grid-cols-[1fr_4rem_8rem_7rem_2rem] gap-2 text-xs text-n-slate-11"
            >
              <span>{{ t('PROPOSALS.FORM.PROCEDURE') }}</span>
              <span>{{ t('PROPOSALS.FORM.QUANTITY') }}</span>
              <span>{{ t('PROPOSALS.FORM.UNIT_AMOUNT') }}</span>
              <span class="text-right">
                {{ t('PROPOSALS.FORM.LINE_TOTAL') }}
              </span>
            </div>
            <div
              v-for="(item, index) in form.items"
              :key="item.id || `new-${index}`"
              class="grid grid-cols-[1fr_4rem_8rem_7rem_2rem] items-center gap-2"
            >
              <select
                v-model="item.clinic_procedure_id"
                :class="SELECT_CLASS"
                :disabled="!editable"
                @change="applySuggestedPrice(item)"
              >
                <option value="" disabled>
                  {{ item.name || t('PROPOSALS.FORM.CHOOSE') }}
                </option>
                <option
                  v-for="procedure in procedures"
                  :key="procedure.id"
                  :value="String(procedure.id)"
                >
                  {{ procedure.name }}
                </option>
              </select>
              <Input
                v-model="item.quantity"
                type="number"
                min="1"
                :disabled="!editable"
              />
              <Input
                v-model="item.unit_amount"
                type="number"
                min="0"
                :disabled="!editable"
              />
              <span class="text-sm text-right text-n-slate-12">
                {{
                  formatCents(
                    Math.round(Number(item.unit_amount) * 100) *
                      Number(item.quantity)
                  )
                }}
              </span>
              <Button
                v-if="editable && form.items.length > 1"
                icon="i-lucide-trash-2"
                variant="ghost"
                color="ruby"
                size="sm"
                :title="t('PROPOSALS.FORM.REMOVE_ITEM')"
                @click="removeItem(index)"
              />
            </div>
            <Button
              v-if="editable"
              :label="t('PROPOSALS.FORM.ADD_ITEM')"
              icon="i-lucide-plus"
              variant="link"
              size="sm"
              class="self-start"
              @click="addItem"
            />
          </div>
        </div>

        <div class="grid grid-cols-3 gap-3">
          <div>
            <p :class="LABEL_CLASS">{{ t('PROPOSALS.FORM.DISCOUNT') }}</p>
            <div class="flex gap-2">
              <select
                v-model="form.discount_kind"
                :class="SELECT_CLASS"
                class="!w-20"
                :disabled="!editable"
              >
                <option value="amount">
                  {{ t('PROPOSALS.FORM.DISCOUNT_AMOUNT') }}
                </option>
                <option value="percent">
                  {{ t('PROPOSALS.FORM.DISCOUNT_PERCENT') }}
                </option>
              </select>
              <Input
                v-model="form.discount_value"
                type="number"
                min="0"
                :disabled="!editable"
              />
            </div>
          </div>
          <label>
            <p :class="LABEL_CLASS">{{ t('PROPOSALS.FORM.INSTALLMENTS') }}</p>
            <select
              v-model="form.installments_count"
              :class="SELECT_CLASS"
              :disabled="!editable"
            >
              <option v-for="count in 12" :key="count" :value="count">
                {{ t('PROPOSALS.FORM.INSTALLMENTS_OPTION', { count }) }}
              </option>
            </select>
          </label>
          <label>
            <p :class="LABEL_CLASS">{{ t('PROPOSALS.FORM.METHOD') }}</p>
            <select
              v-model="form.suggested_method"
              :class="SELECT_CLASS"
              :disabled="!editable"
            >
              <option value="">{{ t('PROPOSALS.FORM.NO_METHOD') }}</option>
              <option v-for="method in METHODS" :key="method" :value="method">
                {{ t(`PROPOSALS.METHOD.${method}`) }}
              </option>
            </select>
          </label>
        </div>

        <TextArea
          v-model="form.notes"
          :label="t('PROPOSALS.FORM.NOTES')"
          :max-length="2000"
          :disabled="!editable"
        />

        <div
          class="flex flex-col gap-1 px-4 py-3 text-sm rounded-lg bg-n-alpha-1"
        >
          <div class="flex justify-between text-n-slate-11">
            <span>{{ t('PROPOSALS.FORM.SUBTOTAL') }}</span>
            <span>{{ formatCents(totals.subtotal) }}</span>
          </div>
          <div v-if="totals.discount" class="flex justify-between text-n-slate-11">
            <span>{{ t('PROPOSALS.FORM.DISCOUNT') }}</span>
            <span>− {{ formatCents(totals.discount) }}</span>
          </div>
          <div class="flex justify-between font-semibold text-n-slate-12">
            <span>{{ t('PROPOSALS.FORM.TOTAL') }}</span>
            <span>{{ formatCents(totals.total) }}</span>
          </div>
          <span
            v-if="totals.installments.length > 1"
            class="text-xs text-right text-n-slate-11"
          >
            {{
              t('PROPOSALS.FORM.INSTALLMENT_VALUE', {
                count: totals.installments.length,
                amount: formatCents(totals.installments.at(-1)),
              })
            }}
          </span>
        </div>

        <div class="flex flex-wrap gap-2">
          <Button
            v-if="editable"
            :label="t('PROPOSALS.FORM.SAVE')"
            :disabled="!canSave"
            :is-loading="saving"
            @click="save"
          />
          <template v-if="quote">
            <Button
              v-if="SENDABLE.includes(status) && !cannotSend"
              :label="t('PROPOSALS.ACTIONS.SEND')"
              icon="i-lucide-send"
              color="teal"
              :is-loading="acting"
              @click="send"
            />
            <Button
              v-else
              :label="t('PROPOSALS.ACTIONS.COPY_LINK')"
              icon="i-lucide-link"
              variant="faded"
              color="slate"
              @click="copyLink"
            />
            <Button
              v-for="[action, label] in actions"
              :key="action"
              :label="t(`PROPOSALS.ACTIONS.${label}`)"
              variant="faded"
              color="slate"
              :disabled="acting"
              @click="act(action)"
            />
            <Button
              v-if="status === 'draft'"
              :label="t('PROPOSALS.ACTIONS.DELETE')"
              variant="ghost"
              color="ruby"
              @click="destroy"
            />
          </template>
        </div>
      </div>

      <div v-if="quote" class="flex flex-col gap-2 w-72">
        <p :class="LABEL_CLASS">{{ t('PROPOSALS.HISTORY') }}</p>
        <div
          v-for="event in quote.events"
          :key="event.id"
          class="flex flex-col px-3 py-2 text-sm rounded-lg outline outline-1 outline-n-weak"
        >
          <span class="text-n-slate-12">
            {{ t(`PROPOSALS.EVENT.${event.event}`) }}
          </span>
          <span class="text-xs text-n-slate-11">
            {{ when(event.created_at) }}
            <template v-if="event.actor_name">
              · {{ t('PROPOSALS.BY', { name: event.actor_name }) }}
            </template>
          </span>
        </div>
      </div>
    </div>
  </div>
</template>
