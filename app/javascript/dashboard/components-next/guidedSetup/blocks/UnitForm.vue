<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import FieldHelpLabel from 'dashboard/components-next/fieldHelp/FieldHelpLabel.vue';
import { FIELD_HELP_KEYS } from 'dashboard/components-next/fieldHelp/fieldHelpKeys';
import GuidedSetupCard from '../GuidedSetupCard.vue';
import CepInput from '../inputs/CepInput.vue';
import PhoneInput from '../inputs/PhoneInput.vue';
import InstagramInput from '../inputs/InstagramInput.vue';
import BusinessHoursEditor from './BusinessHoursEditor.vue';
import { onlyDigits, unitAddressLine } from '../helpers';

// One unit of block 2: Identificação, Endereço (CEP lookup), Contato and Atendimento. `v-model`
// is the unit draft (helpers.emptyUnit); "Salvar unidade" in the footer saves it.
const unit = defineModel({ type: Object, required: true });
const { t } = useI18n();

const hasZip = computed(() => onlyDigits(unit.value.zip_code).length === 8);
const hasStreet = computed(() => !!unit.value.street.trim());

const onZip = value => {
  unit.value.zip_code = value;
  if (value.length < 8)
    Object.assign(unit.value, {
      street: '',
      neighborhood: '',
      city: '',
      state: '',
    });
};
const onFound = address => Object.assign(unit.value, address);
const onState = value => {
  unit.value.state = value.slice(0, 2).toUpperCase();
};
</script>

<template>
  <div class="flex flex-col gap-5">
    <GuidedSetupCard :title="t('GUIDED_SETUP.UNIT_FORM.IDENTIFICATION')">
      <div class="flex flex-col gap-1">
        <FieldHelpLabel
          for="guided-setup-unit-name"
          :label="`${t('GUIDED_SETUP.UNIT_FORM.NAME')} *`"
          :help-key="FIELD_HELP_KEYS.SETUP.UNIT_NAME"
        />
        <Input
          id="guided-setup-unit-name"
          v-model="unit.name"
          :placeholder="t('GUIDED_SETUP.UNIT_FORM.NAME_PLACEHOLDER')"
          :message="t('GUIDED_SETUP.UNIT_FORM.NAME_HELP')"
        />
      </div>
    </GuidedSetupCard>

    <GuidedSetupCard
      :title="t('GUIDED_SETUP.UNIT_FORM.ADDRESS')"
      :description="t('GUIDED_SETUP.UNIT_FORM.ADDRESS_DESCRIPTION')"
    >
      <div class="grid gap-4 sm:grid-cols-3">
        <div class="flex flex-col gap-1">
          <label
            for="guided-setup-unit-zip"
            class="mb-0.5 text-heading-3 text-n-slate-12"
          >
            {{ `${t('GUIDED_SETUP.UNIT_FORM.ZIP')} *` }}
          </label>
          <CepInput
            id="guided-setup-unit-zip"
            :model-value="unit.zip_code"
            @update:model-value="onZip"
            @found="onFound"
          />
        </div>
        <Input
          v-model="unit.number"
          class="sm:col-span-2"
          :label="`${t('GUIDED_SETUP.UNIT_FORM.NUMBER')} *`"
          :placeholder="t('GUIDED_SETUP.UNIT_FORM.NUMBER_PLACEHOLDER')"
          :disabled="!hasZip"
        />
      </div>

      <div
        v-if="hasStreet"
        class="flex items-start gap-3 p-3 border rounded-control border-n-weak bg-n-blue-2"
      >
        <span class="i-lucide-map-pin mt-0.5 size-4 shrink-0 text-n-blue-11" />
        <div class="min-w-0">
          <p class="mb-0 text-xs text-n-slate-11">
            {{ t('GUIDED_SETUP.UNIT_FORM.FOUND') }}
          </p>
          <p class="mb-0 text-sm font-medium text-n-slate-12">
            {{ unitAddressLine(unit) }}
          </p>
        </div>
      </div>

      <div
        v-if="hasZip && !hasStreet"
        class="flex flex-col gap-3 p-3 border rounded-control border-n-amber-7 bg-n-amber-2"
      >
        <p class="mb-0 text-xs text-n-slate-12">
          {{ t('GUIDED_SETUP.UNIT_FORM.COMPLETE_ADDRESS') }}
        </p>
        <div class="grid gap-3 sm:grid-cols-2">
          <Input
            v-model="unit.street"
            :placeholder="t('GUIDED_SETUP.UNIT_FORM.STREET')"
            :aria-label="t('GUIDED_SETUP.UNIT_FORM.STREET')"
          />
          <Input
            v-model="unit.neighborhood"
            :placeholder="t('GUIDED_SETUP.UNIT_FORM.NEIGHBORHOOD')"
            :aria-label="t('GUIDED_SETUP.UNIT_FORM.NEIGHBORHOOD')"
          />
          <Input
            v-model="unit.city"
            :placeholder="t('GUIDED_SETUP.UNIT_FORM.CITY')"
            :aria-label="t('GUIDED_SETUP.UNIT_FORM.CITY')"
          />
          <Input
            :model-value="unit.state"
            maxlength="2"
            :placeholder="t('GUIDED_SETUP.UNIT_FORM.STATE')"
            :aria-label="t('GUIDED_SETUP.UNIT_FORM.STATE')"
            @update:model-value="onState"
          />
        </div>
      </div>

      <div class="flex flex-col gap-1">
        <FieldHelpLabel
          for="guided-setup-unit-reference"
          :label="t('GUIDED_SETUP.UNIT_FORM.REFERENCE')"
          :help-key="FIELD_HELP_KEYS.SETUP.REFERENCE"
        />
        <Input
          id="guided-setup-unit-reference"
          v-model="unit.reference"
          :placeholder="t('GUIDED_SETUP.UNIT_FORM.REFERENCE_PLACEHOLDER')"
        />
      </div>
    </GuidedSetupCard>

    <GuidedSetupCard
      :title="t('GUIDED_SETUP.UNIT_FORM.CONTACT')"
      :description="t('GUIDED_SETUP.UNIT_FORM.CONTACT_DESCRIPTION')"
    >
      <div class="grid gap-4 sm:grid-cols-2">
        <div class="flex flex-col gap-1">
          <label
            for="guided-setup-unit-phone"
            class="mb-0.5 text-heading-3 text-n-slate-12"
          >
            {{ t('GUIDED_SETUP.UNIT_FORM.PHONE') }}
          </label>
          <PhoneInput
            id="guided-setup-unit-phone"
            v-model="unit.phone"
            :placeholder="t('GUIDED_SETUP.UNIT_FORM.PHONE_PLACEHOLDER')"
          />
        </div>
        <Input
          v-model="unit.website_url"
          :label="t('GUIDED_SETUP.UNIT_FORM.SITE')"
          :placeholder="t('GUIDED_SETUP.UNIT_FORM.SITE_PLACEHOLDER')"
        />
      </div>
      <div class="flex flex-col gap-1">
        <label
          for="guided-setup-unit-instagram"
          class="mb-0.5 text-heading-3 text-n-slate-12"
        >
          {{ t('GUIDED_SETUP.UNIT_FORM.INSTAGRAM') }}
        </label>
        <InstagramInput
          id="guided-setup-unit-instagram"
          v-model="unit.instagram_url"
          :placeholder="t('GUIDED_SETUP.UNIT_FORM.INSTAGRAM_PLACEHOLDER')"
        />
      </div>
    </GuidedSetupCard>

    <GuidedSetupCard :title="t('GUIDED_SETUP.UNIT_FORM.SERVICE')">
      <FieldHelpLabel
        :label="`${t('GUIDED_SETUP.UNIT_FORM.HOURS')} *`"
        :help-key="FIELD_HELP_KEYS.SETUP.BUSINESS_HOURS"
      />
      <BusinessHoursEditor v-model="unit.business_hours" />
      <div
        class="flex items-start justify-between gap-4 p-4 border rounded-control border-n-weak"
      >
        <div>
          <FieldHelpLabel
            for="guided-setup-unit-telemedicine"
            :label="t('GUIDED_SETUP.UNIT_FORM.TELEMEDICINE')"
            :help-key="FIELD_HELP_KEYS.SETUP.TELEMEDICINE"
          />
          <p class="mt-1 mb-0 text-xs text-n-slate-11">
            {{ t('GUIDED_SETUP.UNIT_FORM.TELEMEDICINE_HELP') }}
          </p>
        </div>
        <Switch
          id="guided-setup-unit-telemedicine"
          v-model="unit.telemedicine"
        />
      </div>
    </GuidedSetupCard>
  </div>
</template>
