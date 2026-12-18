<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';
import FieldHelpLabel from 'dashboard/components-next/fieldHelp/FieldHelpLabel.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import ErpItemPicker from 'dashboard/components-next/clinic/ErpItemPicker.vue';
import { useErpCatalog } from 'dashboard/composables/useErpCatalog';
import ListEditor from './ListEditor.vue';
import ProfessionalPrices from './ProfessionalPrices.vue';
import ProfessionalLoginAccess from 'dashboard/components-next/prontuario/ProfessionalLoginAccess.vue';
import {
  AGE_SCOPES,
  PROFESSIONAL_LIMITS,
  PROFESSIONAL_PREFIXES,
  WEEKDAYS,
  takenInsurers,
} from '../helpers';

// One professional: profile and care are shared by every unit; schedule, insurers and prices are this unit's.
const props = defineProps({
  professional: { type: Object, required: true },
  unit: { type: Object, required: true },
  specialties: { type: Array, default: () => [] },
  insurers: { type: Array, default: () => [] },
  procedures: { type: Array, default: () => [] },
  disabled: { type: Boolean, default: false },
  isSaving: { type: Boolean, default: false },
  // Prices point at a saved link, so they only show once the professional is saved in this unit.
  savedInUnit: { type: Boolean, default: false },
});

const emit = defineEmits(['save', 'cancel', 'accessChanged']);
const { t } = useI18n();
const { isConnected: erpConnected } = useErpCatalog();

const draft = ref(props.professional);
const link = computed(() =>
  draft.value.units.find(item => item.clinic_unit_id === props.unit.id)
);
// Acesso (the professional's login) is on the Prontuário Auris: on the Free plan
// the tab shows it with a padlock (ProfessionalLoginAccess).
const SECTIONS = [
  'PROFILE',
  'CARE',
  'SCHEDULE',
  'INSURERS',
  'PRICES',
  'ACCESS',
];
const section = ref(0);
const sectionTabs = computed(() =>
  SECTIONS.map(key => ({
    label: t(`CLINIC_SETTINGS.PROFESSIONALS.SECTIONS.${key}`),
  }))
);
const current = computed(() => SECTIONS[section.value]);

const accessChanged = professional => {
  draft.value.access = professional.access;
  emit('accessChanged');
};

const prefixOptions = PROFESSIONAL_PREFIXES.map(value => ({
  value,
  label: value
    ? t(`CLINIC_SETTINGS.PROFESSIONALS.PREFIX.${value.toUpperCase()}`)
    : '—',
}));
const ageOptions = AGE_SCOPES.map(value => ({
  value,
  label: t(`CLINIC_SETTINGS.PROFESSIONALS.AGE_SCOPE.${value.toUpperCase()}`),
}));
const scopeOptions = ['all', 'listed'].map(value => ({
  value,
  label: t(
    `CLINIC_SETTINGS.PROFESSIONALS.INSURERS_SCOPE.${value.toUpperCase()}`
  ),
}));

const suggestedSpecialties = computed(() =>
  props.specialties.filter(
    name =>
      !draft.value.specialties.some(
        item => item.toLowerCase() === name.toLowerCase()
      )
  )
);
const addSpecialty = name => {
  if (draft.value.specialties.length >= PROFESSIONAL_LIMITS.specialties) return;
  draft.value.specialties = [...draft.value.specialties, name];
};

const intervals = weekday =>
  link.value.schedules.filter(item => item.weekday === weekday);
const addInterval = weekday => {
  link.value.schedules.push({ weekday, starts_at: '', ends_at: '', note: '' });
};
const removeInterval = interval => {
  link.value.schedules = link.value.schedules.filter(item => item !== interval);
};

const unitInsurers = computed(() =>
  props.insurers.filter(insurer => insurer.active)
);
const ruleFor = insurer =>
  link.value.insurers.find(item => item.clinic_insurer_id === insurer.id);
const attends = insurer =>
  takenInsurers([insurer], props.unit.insurance_acceptance, link.value).length >
  0;
// "All" keeps a line only for the ones excluded; "listed" keeps one for each insurer taken.
const setAttends = (insurer, value) => {
  const others = link.value.insurers.filter(
    item => item.clinic_insurer_id !== insurer.id
  );
  const listed = link.value.insurers_scope === 'listed';
  if (value === listed) {
    others.push({
      clinic_insurer_id: insurer.id,
      excluded: !value,
      exclusion_reason: '',
    });
  }
  link.value.insurers = others;
};
const changeScope = scope => {
  link.value.insurers_scope = scope;
  link.value.insurers = [];
};
const takenByProfessional = computed(() =>
  takenInsurers(props.insurers, props.unit.insurance_acceptance, link.value)
);

// CLINIC_FIELD_HELP keys for the fields rendered in loops.
const HELP = {
  instagram_url: 'PROFESSIONAL.INSTAGRAM',
  integration_code: 'PROFESSIONAL.INTEGRATION',
  private_payment_note: 'PROFESSIONAL.PRIVATE_PAYMENT',
  absence_reason: 'PROFESSIONAL.ABSENCE',
  absence_note: 'PROFESSIONAL.ABSENCE',
};

const canSave = computed(() => !props.disabled && draft.value.name.trim());
</script>

<template>
  <div
    class="flex flex-col gap-4 p-4 rounded-xl outline outline-1 outline-n-weak"
  >
    <div class="flex flex-wrap items-center justify-between gap-3">
      <h3 class="text-base font-semibold text-n-slate-12">
        {{ draft.name || t('CLINIC_SETTINGS.PROFESSIONALS.NEW') }}
      </h3>
      <div class="flex gap-2">
        <Button
          :label="t('CLINIC_SETTINGS.CANCEL')"
          variant="faded"
          color="slate"
          size="sm"
          @click="emit('cancel')"
        />
        <Button
          v-if="!disabled"
          :label="t('CLINIC_SETTINGS.SAVE')"
          :is-loading="isSaving"
          :disabled="!canSave"
          size="sm"
          @click="emit('save', draft)"
        />
      </div>
    </div>
    <TabBar
      :tabs="sectionTabs"
      :initial-active-tab="section"
      @tab-changed="tab => (section = sectionTabs.indexOf(tab))"
    />

    <div v-if="current === 'PROFILE'" class="flex flex-col gap-4">
      <div class="grid grid-cols-1 gap-3 md:grid-cols-[8rem_1fr]">
        <Select
          v-model="draft.prefix"
          class="self-end !w-full [&>select]:w-full"
          :options="prefixOptions"
          :disabled="disabled"
        />
        <div class="flex flex-col min-w-0 gap-1">
          <FieldHelpLabel
            :label="t('CLINIC_SETTINGS.PROFESSIONALS.NAME')"
            help-key="PROFESSIONAL.NAME"
            for="clinic-professional-name"
          />
          <Input
            id="clinic-professional-name"
            v-model="draft.name"
            :disabled="disabled"
          />
        </div>
      </div>
      <div class="grid grid-cols-2 gap-3 md:grid-cols-4">
        <Input
          v-for="field in ['council', 'council_number', 'council_uf', 'rqe']"
          :key="field"
          v-model="draft[field]"
          :label="
            t(`CLINIC_SETTINGS.PROFESSIONALS.FIELDS.${field.toUpperCase()}`)
          "
          :disabled="disabled"
        />
      </div>
      <ListEditor
        v-model="draft.specialties"
        :label="t('CLINIC_SETTINGS.PROFESSIONALS.FIELDS.SPECIALTIES')"
        help-key="PROFESSIONAL.SPECIALTIES"
        :max="PROFESSIONAL_LIMITS.specialties"
        :disabled="disabled"
      />
      <div
        v-if="!disabled && suggestedSpecialties.length"
        class="flex flex-wrap gap-2"
      >
        <button
          v-for="name in suggestedSpecialties"
          :key="name"
          type="button"
          class="px-2 py-1 text-xs rounded-md bg-n-slate-3 text-n-slate-12"
          @click="addSpecialty(name)"
        >
          + {{ name }}
        </button>
      </div>
      <ListEditor
        v-for="field in ['education', 'differentials', 'experiences']"
        :key="field"
        v-model="draft[field]"
        :label="
          t(`CLINIC_SETTINGS.PROFESSIONALS.FIELDS.${field.toUpperCase()}`)
        "
        :help-key="`PROFESSIONAL.${field.toUpperCase()}`"
        :max="PROFESSIONAL_LIMITS[field]"
        :disabled="disabled"
      />
      <div class="grid grid-cols-1 gap-3 md:grid-cols-2">
        <div
          v-for="field in erpConnected
            ? ['instagram_url']
            : ['instagram_url', 'integration_code']"
          :key="field"
          class="flex flex-col min-w-0 gap-1"
        >
          <FieldHelpLabel
            :label="
              t(
                field === 'instagram_url'
                  ? 'CLINIC_SETTINGS.PROFESSIONALS.FIELDS.INSTAGRAM_URL'
                  : 'CLINIC_SETTINGS.INSURANCE.INTEGRATION_CODE'
              )
            "
            :help-key="HELP[field]"
            :for="`clinic-professional-${field}`"
          />
          <Input
            :id="`clinic-professional-${field}`"
            v-model="draft[field]"
            :disabled="disabled"
          />
        </div>
        <ErpItemPicker
          v-if="erpConnected"
          v-model:code="draft.integration_code"
          v-model:name="draft.integration_name"
          category="professionals"
          :disabled="disabled"
        />
      </div>
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Switch v-model="draft.active" :disabled="disabled" />
        {{ t('CLINIC_SETTINGS.PROFESSIONALS.FIELDS.ACTIVE') }}
      </label>
    </div>

    <div v-else-if="current === 'CARE'" class="flex flex-col gap-4">
      <div
        class="grid items-end grid-cols-1 gap-3 md:grid-cols-[12rem_6rem_6rem_1fr]"
      >
        <span class="flex items-center min-w-0">
          <Select
            v-model="draft.age_scope"
            class="!w-full [&>select]:w-full"
            :options="ageOptions"
            :disabled="disabled"
          />
          <FieldHelp help-key="PROFESSIONAL.AGE_RANGE" />
        </span>
        <template v-if="draft.age_scope === 'range'">
          <Input
            v-model="draft.min_age"
            type="number"
            :label="t('CLINIC_SETTINGS.PROFESSIONALS.FIELDS.MIN_AGE')"
            :disabled="disabled"
          />
          <Input
            v-model="draft.max_age"
            type="number"
            :label="t('CLINIC_SETTINGS.PROFESSIONALS.FIELDS.MAX_AGE')"
            :disabled="disabled"
          />
          <div class="flex flex-col min-w-0 gap-1">
            <FieldHelpLabel
              :label="t('CLINIC_SETTINGS.PROFESSIONALS.FIELDS.AGE_NOTE')"
              help-key="PROFESSIONAL.AGE_NOTE"
              for="clinic-professional-age-note"
            />
            <Input
              id="clinic-professional-age-note"
              v-model="draft.age_note"
              :disabled="disabled"
            />
          </div>
        </template>
      </div>
      <ListEditor
        v-for="field in ['symptoms', 'conditions']"
        :key="field"
        v-model="draft[field]"
        :label="
          t(`CLINIC_SETTINGS.PROFESSIONALS.FIELDS.${field.toUpperCase()}`)
        "
        :help-key="`PROFESSIONAL.${field.toUpperCase()}`"
        :max="20"
        :disabled="disabled"
      />
      <div class="flex flex-col min-w-0 gap-1">
        <FieldHelpLabel
          :label="t('CLINIC_SETTINGS.PROFESSIONALS.FIELDS.WHEN_TO_SEEK')"
          help-key="PROFESSIONAL.WHEN_TO_SEEK"
          for="clinic-professional-when-to-seek"
        />
        <TextArea
          id="clinic-professional-when-to-seek"
          v-model="draft.when_to_seek"
          :max-length="1000"
          :disabled="disabled"
        />
      </div>
      <div
        v-for="field in [
          'private_payment_note',
          'absence_reason',
          'absence_note',
        ]"
        :key="field"
        class="flex flex-col min-w-0 gap-1"
      >
        <FieldHelpLabel
          :label="
            t(`CLINIC_SETTINGS.PROFESSIONALS.FIELDS.${field.toUpperCase()}`)
          "
          :help-key="HELP[field]"
          :for="`clinic-professional-${field}`"
        />
        <Input
          :id="`clinic-professional-${field}`"
          v-model="draft[field]"
          :disabled="disabled"
        />
      </div>
    </div>

    <div
      v-else-if="current === 'SCHEDULE'"
      class="flex flex-col divide-y divide-n-weak"
    >
      <span class="pb-3 text-sm font-medium text-n-slate-12">
        {{ t('CLINIC_FIELD_HELP.PROFESSIONAL.SCHEDULE.TITLE') }}
        <FieldHelp help-key="PROFESSIONAL.SCHEDULE" />
      </span>
      <div
        v-for="weekday in WEEKDAYS"
        :key="weekday"
        class="grid grid-cols-1 gap-3 py-3 md:grid-cols-[10rem_1fr]"
      >
        <span class="text-sm text-n-slate-12">
          {{ t(`CLINIC_SETTINGS.WEEKDAYS.${weekday}`) }}
        </span>
        <div class="flex flex-col gap-2">
          <div
            v-for="(interval, index) in intervals(weekday)"
            :key="index"
            class="grid items-center grid-cols-[7rem_7rem_1fr_auto] gap-2"
          >
            <Input
              v-model="interval.starts_at"
              type="time"
              :disabled="disabled"
            />
            <Input
              v-model="interval.ends_at"
              type="time"
              :disabled="disabled"
            />
            <Input
              v-model="interval.note"
              :placeholder="t('CLINIC_SETTINGS.HOURS.NOTE')"
              :disabled="disabled"
            />
            <Button
              v-if="!disabled"
              icon="i-lucide-trash-2"
              variant="ghost"
              color="slate"
              size="sm"
              @click="removeInterval(interval)"
            />
          </div>
          <Button
            v-if="!disabled"
            class="self-start"
            :label="t('CLINIC_SETTINGS.PROFESSIONALS.ADD_INTERVAL')"
            icon="i-lucide-plus"
            variant="link"
            size="sm"
            @click="addInterval(weekday)"
          />
        </div>
      </div>
    </div>

    <div v-else-if="current === 'INSURERS'" class="flex flex-col gap-3">
      <span class="text-sm font-medium text-n-slate-12">
        {{ t('CLINIC_FIELD_HELP.PROFESSIONAL.INSURERS.TITLE') }}
        <FieldHelp help-key="PROFESSIONAL.INSURERS" />
      </span>
      <p
        v-if="unit.insurance_acceptance === 'none'"
        class="text-sm text-n-slate-11"
      >
        {{ t('CLINIC_SETTINGS.PROFESSIONALS.UNIT_TAKES_NO_INSURANCE') }}
      </p>
      <template v-else>
        <Select
          :model-value="link.insurers_scope"
          :options="scopeOptions"
          :disabled="disabled"
          @update:model-value="changeScope"
        />
        <div
          v-for="insurer in unitInsurers"
          :key="insurer.id"
          class="grid items-center grid-cols-1 gap-3 md:grid-cols-[1fr_auto_1fr]"
        >
          <span class="text-sm text-n-slate-12">{{ insurer.name }}</span>
          <Switch
            :model-value="attends(insurer)"
            :disabled="disabled"
            @update:model-value="value => setAttends(insurer, value)"
          />
          <Input
            v-if="ruleFor(insurer)?.excluded"
            v-model="ruleFor(insurer).exclusion_reason"
            :placeholder="t('CLINIC_SETTINGS.INSURANCE.EXCLUSION_REASON')"
            :disabled="disabled"
          />
        </div>
      </template>
    </div>

    <ProfessionalPrices
      v-else-if="current === 'PRICES'"
      :professional-id="professional.id"
      :unit-id="unit.id"
      :saved="savedInUnit"
      :procedures="procedures"
      :insurers="takenByProfessional"
      :disabled="disabled"
    />

    <ProfessionalLoginAccess
      v-else-if="current === 'ACCESS'"
      :professional="draft"
      @changed="accessChanged"
    />
  </div>
</template>
