<script setup>
import { onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import ClinicUnitRecordsAPI from 'dashboard/api/clinicUnitRecords';
import Button from 'dashboard/components-next/button/Button.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';

// The unit's private price tables (padrão, à vista, social); the prices live on the procedures.
const props = defineProps({
  unitId: { type: Number, required: true },
  disabled: { type: Boolean, default: false },
});

const { t } = useI18n();
const tables = ref([]);
const isSaving = ref(false);

const load = async () => {
  const { data } = await ClinicUnitRecordsAPI.list(
    props.unitId,
    'price_tables'
  );
  tables.value = data.payload;
};

const add = () => {
  tables.value.push({ name: '', notes: '', active: true });
};

const save = async () => {
  isSaving.value = true;
  try {
    await Promise.all(
      tables.value
        .filter(table => table.name.trim())
        .map(table =>
          ClinicUnitRecordsAPI.save(props.unitId, 'price_tables', table)
        )
    );
    await load();
    useAlert(t('CLINIC_SETTINGS.SAVED'));
  } catch (error) {
    useAlert(t('CLINIC_SETTINGS.SAVE_ERROR'));
  } finally {
    isSaving.value = false;
  }
};

onMounted(load);
</script>

<template>
  <section class="flex flex-col gap-3">
    <div class="flex items-center justify-between">
      <h3 class="text-sm font-semibold text-n-slate-12">
        {{ t('CLINIC_SETTINGS.INSURANCE.PRICE_TABLES') }}
        <FieldHelp help-key="SETUP.PRICE_TABLE" />
      </h3>
      <Button
        v-if="!disabled"
        :label="t('CLINIC_SETTINGS.SAVE')"
        :is-loading="isSaving"
        size="sm"
        variant="outline"
        @click="save"
      />
    </div>
    <p v-if="!tables.length" class="text-sm text-n-slate-11">
      {{ t('CLINIC_SETTINGS.INSURANCE.NO_PRICE_TABLES') }}
    </p>
    <div
      v-for="(table, index) in tables"
      :key="table.id || `new-${index}`"
      class="grid items-center grid-cols-1 gap-2 md:grid-cols-[1fr_2fr_auto]"
    >
      <Input
        v-model="table.name"
        :placeholder="t('CLINIC_SETTINGS.FIELDS.NAME')"
        :disabled="disabled"
      />
      <Input
        v-model="table.notes"
        :placeholder="t('CLINIC_SETTINGS.INSURANCE.NOTES')"
        :disabled="disabled"
      />
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Switch v-model="table.active" :disabled="disabled" />
        {{ t('CLINIC_SETTINGS.INSURANCE.ACTIVE') }}
      </label>
    </div>
    <Button
      v-if="!disabled"
      class="self-start"
      :label="t('CLINIC_SETTINGS.INSURANCE.ADD_PRICE_TABLE')"
      icon="i-lucide-plus"
      variant="link"
      size="sm"
      @click="add"
    />
  </section>
</template>
