<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// The two help icons next to a clinic field label: (i) "what to fill in" and the robot
// "how Auris uses it". Both open the same dialog; the icon only picks the starting tab.
const props = defineProps({
  // Area + field under CLINIC_FIELD_HELP, e.g. 'UNIT.ADDRESS' (see FIELD_HELP_KEYS).
  helpKey: { type: String, required: true },
  // Hides the robot icon and its tab when the field doesn't change the conversation.
  withoutAuris: { type: Boolean, default: false },
});

const { t, te, tm, rt } = useI18n();
const accountId = useMapGetter('getCurrentAccountId');
const accountGetter = useMapGetter('accounts/getAccount');

const dialogRef = ref(null);
const tab = ref('WHAT');

const base = computed(() => `CLINIC_FIELD_HELP.${props.helpKey}`);
const params = computed(() => ({
  clinic:
    accountGetter.value(accountId.value)?.name?.trim() ||
    t('CLINIC_FIELD_HELP.UI.CLINIC_FALLBACK'),
}));
const text = key => t(`${base.value}.${key}`, params.value);
const title = computed(() => text('TITLE'));
const examples = computed(() => {
  const items = tm(`${base.value}.EXAMPLES`);
  return Array.isArray(items) ? items.map(item => rt(item, params.value)) : [];
});
const hasConversation = computed(() => te(`${base.value}.PATIENT`));

const tabs = computed(() =>
  ['WHAT', 'HOW']
    .filter(key => key === 'WHAT' || !props.withoutAuris)
    .map(key => ({
      key,
      icon: key === 'WHAT' ? 'i-lucide-info' : 'i-lucide-bot',
      label: t(`CLINIC_FIELD_HELP.UI.${key}_TAB`),
    }))
);

// `**text**` becomes bold, without v-html.
const parts = value =>
  value
    .split(/(\*\*[^*]+\*\*)/g)
    .filter(Boolean)
    .map(part =>
      part.startsWith('**') && part.endsWith('**')
        ? { bold: true, value: part.slice(2, -2) }
        : { bold: false, value: part }
    );

const open = key => {
  tab.value = key;
  dialogRef.value?.open();
};
</script>

<template>
  <span class="inline-flex items-center gap-0.5 align-middle ltr:ml-1 rtl:mr-1">
    <button
      v-for="item in tabs"
      :key="item.key"
      type="button"
      class="inline-flex items-center justify-center rounded size-5 text-n-slate-11 hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
      :class="
        item.key === 'HOW' ? 'hover:text-n-brand' : 'hover:text-n-slate-12'
      "
      :aria-label="t(`CLINIC_FIELD_HELP.UI.${item.key}_ARIA`, { title })"
      :title="item.label"
      @click.stop.prevent="open(item.key)"
    >
      <Icon :icon="item.icon" class="size-4" />
    </button>
    <Dialog
      ref="dialogRef"
      :title="title"
      :show-cancel-button="false"
      :show-confirm-button="false"
      overflow-y-auto
    >
      <div class="flex flex-col gap-4">
        <div
          role="tablist"
          class="grid gap-1 p-1 rounded-lg bg-n-alpha-2"
          :class="tabs.length > 1 ? 'grid-cols-2' : 'grid-cols-1'"
        >
          <button
            v-for="item in tabs"
            :key="item.key"
            type="button"
            role="tab"
            :aria-selected="tab === item.key"
            class="flex items-center justify-center gap-1.5 px-2 py-1.5 text-sm rounded-md"
            :class="
              tab === item.key
                ? 'bg-n-solid-1 text-n-slate-12 shadow-sm'
                : 'text-n-slate-11 hover:text-n-slate-12'
            "
            @click="tab = item.key"
          >
            <Icon :icon="item.icon" class="size-3.5" />
            {{ item.label }}
          </button>
        </div>

        <div v-if="tab === 'WHAT'" role="tabpanel" class="flex flex-col gap-3">
          <p
            class="text-sm leading-relaxed whitespace-pre-line text-n-slate-12"
          >
            <template v-for="(part, i) in parts(text('WHAT'))" :key="i">
              <strong v-if="part.bold" class="font-semibold">{{
                part.value
              }}</strong>
              <template v-else>{{ part.value }}</template>
            </template>
          </p>
          <div
            v-if="examples.length"
            class="flex flex-col gap-2 p-3 rounded-lg outline outline-1 outline-n-weak bg-n-alpha-1"
          >
            <span
              class="flex items-center gap-1.5 text-xs font-medium text-n-slate-11"
            >
              <Icon icon="i-lucide-lightbulb" class="size-3.5" />
              {{ t('CLINIC_FIELD_HELP.UI.EXAMPLES') }}
            </span>
            <ul class="flex flex-col gap-1.5">
              <li
                v-for="example in examples"
                :key="example"
                class="text-sm leading-snug border-n-slate-6 ltr:border-l-2 ltr:pl-3 rtl:border-r-2 rtl:pr-3 text-n-slate-12"
              >
                {{ example }}
              </li>
            </ul>
          </div>
        </div>

        <div v-else role="tabpanel" class="flex flex-col gap-3">
          <p
            class="text-sm leading-relaxed whitespace-pre-line text-n-slate-12"
          >
            <template v-for="(part, i) in parts(text('HOW'))" :key="i">
              <strong v-if="part.bold" class="font-semibold">{{
                part.value
              }}</strong>
              <template v-else>{{ part.value }}</template>
            </template>
          </p>
          <div
            v-if="hasConversation"
            class="flex flex-col gap-2 p-3 rounded-lg outline outline-1 outline-n-weak bg-n-alpha-1"
          >
            <span
              class="flex items-center gap-1.5 text-xs font-medium text-n-slate-11"
            >
              <Icon icon="i-lucide-message-square" class="size-3.5" />
              {{ t('CLINIC_FIELD_HELP.UI.CONVERSATION') }}
            </span>
            <p
              class="flex flex-col px-2.5 py-1.5 text-sm leading-snug rounded-md outline outline-1 outline-n-weak bg-n-solid-1 text-n-slate-12"
            >
              <span class="text-xs font-medium text-n-slate-11">
                {{ t('CLINIC_FIELD_HELP.UI.PATIENT') }}
              </span>
              {{ text('PATIENT') }}
            </p>
            <p
              class="flex flex-col px-2.5 py-1.5 text-sm leading-snug rounded-md outline outline-1 outline-n-brand/20 bg-n-brand/5 text-n-slate-12"
            >
              <span
                class="flex items-center gap-1 text-xs font-medium text-n-brand"
              >
                <Icon icon="i-lucide-bot" class="size-3" />
                {{ t('CLINIC_FIELD_HELP.UI.AURIS') }}
              </span>
              {{ text('AURIS') }}
            </p>
          </div>
        </div>
      </div>
      <template #footer>
        <div class="flex justify-end">
          <Button
            :label="t('CLINIC_FIELD_HELP.UI.CLOSE')"
            variant="faded"
            color="slate"
            size="sm"
            type="button"
            @click="dialogRef.close()"
          />
        </div>
      </template>
    </Dialog>
  </span>
</template>
