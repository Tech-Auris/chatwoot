<script setup>
// Trackable WhatsApp links: a short `/w/<slug>` URL the clinic publishes on its
// landing page, site, bio or Google Meu Negócio. Opening it lands on the
// inbox's WhatsApp with the pre-filled message plus `(cód. <code>)`; the code
// in the lead's first message gives the conversation the link's origin and
// campaign (Conversations::TrackedLinkAttributionService).
import { computed, onMounted, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { ORIGEM_OPTIONS } from 'dashboard/helper/origemOptions';
import TrackedLinksAPI from 'dashboard/api/trackedLinks';

const { t } = useI18n();
const store = useStore();
const whatsappInboxes = useMapGetter('inboxes/getWhatsAppInboxes');

const links = ref([]);
const isSaving = ref(false);
const editing = ref(null);

const emptyDraft = () => ({
  id: null,
  name: '',
  inbox_id: null,
  origem: '',
  campaign_name: '',
  message_text: '',
  code: '',
  url: '',
});
const draft = reactive(emptyDraft());

const canSave = computed(
  () =>
    draft.name.trim() &&
    draft.inbox_id &&
    draft.origem &&
    draft.message_text.trim()
);

const fetchLinks = async () => {
  const { data } = await TrackedLinksAPI.get();
  links.value = data.payload;
};

const startCreate = () => {
  Object.assign(draft, emptyDraft());
  editing.value = 'new';
};

const startEdit = link => {
  Object.assign(draft, emptyDraft(), link);
  editing.value = link.id;
};

const cancelEdit = () => {
  editing.value = null;
};

const save = async () => {
  const payload = {
    name: draft.name.trim(),
    inbox_id: draft.inbox_id,
    origem: draft.origem,
    campaign_name: draft.campaign_name?.trim() || null,
    message_text: draft.message_text.trim(),
  };
  isSaving.value = true;
  try {
    if (draft.id) {
      await TrackedLinksAPI.update(draft.id, payload);
    } else {
      await TrackedLinksAPI.create(payload);
    }
    useAlert(t('MARKETING_ANALYTICS.TRACKED_LINKS.SAVE_SUCCESS'));
    cancelEdit();
    await fetchLinks();
  } catch (error) {
    useAlert(
      error?.response?.data?.message ||
        t('MARKETING_ANALYTICS.TRACKED_LINKS.SAVE_ERROR')
    );
  } finally {
    isSaving.value = false;
  }
};

const deactivate = async link => {
  if (
    !window.confirm(
      t('MARKETING_ANALYTICS.TRACKED_LINKS.DEACTIVATE_CONFIRM', {
        name: link.name,
      })
    )
  )
    return;
  await TrackedLinksAPI.delete(link.id);
  await fetchLinks();
};

const reactivate = async link => {
  await TrackedLinksAPI.update(link.id, { active: true });
  await fetchLinks();
};

const copyLink = async link => {
  await copyTextToClipboard(link.url);
  useAlert(t('MARKETING_ANALYTICS.TRACKED_LINKS.COPIED'));
};

const displayUrl = url => url.replace(/^https?:\/\//, '');

onMounted(() => {
  store.dispatch('inboxes/get');
  fetchLinks();
});
</script>

<template>
  <section
    class="rounded-card border border-n-weak bg-n-solid-1 shadow-card p-6"
  >
    <header class="flex items-start justify-between gap-4 mb-4">
      <div>
        <h3 class="mb-0 font-display text-base font-bold text-n-slate-12">
          {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.TITLE') }}
        </h3>
        <p class="text-sm text-n-slate-11 mt-1">
          {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.DESCRIPTION') }}
        </p>
      </div>
      <button
        v-if="editing !== 'new' && whatsappInboxes.length"
        type="button"
        class="shrink-0 rounded bg-n-brand hover:bg-n-brand/90 text-white px-3 py-1.5 text-sm font-medium"
        @click="startCreate"
      >
        {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.NEW') }}
      </button>
    </header>

    <form
      v-if="editing !== null"
      class="mb-4 rounded-md border border-n-brand-solid/40 bg-n-alpha-1 p-4 grid grid-cols-1 md:grid-cols-2 gap-3 text-sm"
      @submit.prevent="save"
    >
      <h4 class="col-span-full font-medium text-n-slate-12">
        {{
          draft.id
            ? t('MARKETING_ANALYTICS.TRACKED_LINKS.EDIT_TITLE')
            : t('MARKETING_ANALYTICS.TRACKED_LINKS.NEW_TITLE')
        }}
      </h4>
      <label class="flex flex-col gap-1">
        <span class="text-n-slate-11">
          {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.NAME') }}
          <span class="text-n-ruby-10">*</span>
        </span>
        <input
          v-model="draft.name"
          type="text"
          class="rounded border border-n-strong bg-n-solid-2 px-2 py-1.5 text-n-slate-12"
        />
      </label>

      <label class="flex flex-col gap-1">
        <span class="text-n-slate-11">
          {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.INBOX') }}
          <span class="text-n-ruby-10">*</span>
        </span>
        <select
          v-model="draft.inbox_id"
          class="rounded border border-n-strong bg-n-solid-2 px-2 py-1.5 text-n-slate-12"
        >
          <option :value="null" disabled>—</option>
          <option
            v-for="inbox in whatsappInboxes"
            :key="inbox.id"
            :value="inbox.id"
          >
            {{ inbox.name }} · {{ inbox.phone_number }}
          </option>
        </select>
      </label>

      <label class="flex flex-col gap-1">
        <span class="text-n-slate-11">
          {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.ORIGEM') }}
          <span class="text-n-ruby-10">*</span>
        </span>
        <select
          v-model="draft.origem"
          class="rounded border border-n-strong bg-n-solid-2 px-2 py-1.5 text-n-slate-12"
        >
          <option value="" disabled>—</option>
          <option
            v-for="origem in ORIGEM_OPTIONS"
            :key="origem"
            :value="origem"
          >
            {{ origem }}
          </option>
        </select>
      </label>

      <label class="flex flex-col gap-1">
        <span class="text-n-slate-11">
          {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.CAMPAIGN') }}
        </span>
        <input
          v-model="draft.campaign_name"
          type="text"
          class="rounded border border-n-strong bg-n-solid-2 px-2 py-1.5 text-n-slate-12"
        />
      </label>

      <label class="col-span-full flex flex-col gap-1">
        <span class="text-n-slate-11">
          {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.MESSAGE') }}
          <span class="text-n-ruby-10">*</span>
        </span>
        <textarea
          v-model="draft.message_text"
          rows="3"
          class="rounded border border-n-strong bg-n-solid-2 px-2 py-1.5 text-n-slate-12"
        />
        <span class="text-xs text-n-slate-11">
          {{
            t('MARKETING_ANALYTICS.TRACKED_LINKS.MESSAGE_HINT', {
              code:
                draft.code || t('MARKETING_ANALYTICS.TRACKED_LINKS.NEW_CODE'),
            })
          }}
        </span>
      </label>

      <div v-if="draft.url" class="col-span-full flex flex-col gap-1">
        <span class="text-n-slate-11">
          {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.URL') }}
        </span>
        <code class="text-n-blue-11">{{ draft.url }}</code>
      </div>

      <div class="col-span-full flex justify-end gap-2">
        <button
          type="button"
          class="rounded border border-n-strong text-n-slate-12 px-3 py-1.5 text-sm"
          @click="cancelEdit"
        >
          {{ t('MARKETING_ANALYTICS.CANCEL') }}
        </button>
        <button
          type="submit"
          :disabled="!canSave || isSaving"
          class="rounded bg-n-brand hover:bg-n-brand/90 text-white px-3 py-1.5 text-sm font-medium disabled:opacity-50"
        >
          {{ t('MARKETING_ANALYTICS.SAVE') }}
        </button>
      </div>
    </form>

    <p
      v-if="!whatsappInboxes.length"
      class="text-sm text-n-slate-11 text-center py-8"
    >
      {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.NO_INBOXES') }}
    </p>
    <p
      v-else-if="!links.length && editing === null"
      class="text-sm text-n-slate-11 text-center py-8"
    >
      {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.EMPTY') }}
    </p>

    <div v-if="links.length" class="overflow-x-auto">
      <table class="w-full text-sm">
        <thead>
          <tr class="text-left text-xs uppercase text-n-slate-11">
            <th class="py-2 pr-3 font-semibold tracking-wide">
              {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.HEADERS.NAME') }}
            </th>
            <th class="py-2 pr-3 font-semibold tracking-wide">
              {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.HEADERS.ORIGEM') }}
            </th>
            <th class="py-2 pr-3 font-semibold tracking-wide">
              {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.HEADERS.LINK') }}
            </th>
            <th class="py-2 pr-3 font-semibold tracking-wide text-right">
              {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.HEADERS.CLICKS') }}
            </th>
            <th class="py-2 pr-3 font-semibold tracking-wide text-right">
              {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.HEADERS.CONVERSATIONS') }}
            </th>
            <th class="py-2" />
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="link in links"
            :key="link.id"
            class="border-t border-n-weak align-top"
            :class="{ 'opacity-60': !link.active }"
          >
            <td class="py-3 pr-3">
              <div class="flex items-center gap-2">
                <span class="font-medium text-n-slate-12">{{ link.name }}</span>
                <span
                  v-if="!link.active"
                  class="text-[11px] text-n-slate-11 border border-n-strong rounded-full px-2 py-0.5"
                >
                  {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.INACTIVE_TAG') }}
                </span>
              </div>
              <div class="text-xs text-n-slate-11">{{ link.inbox_name }}</div>
            </td>
            <td class="py-3 pr-3">
              <span
                class="inline-block rounded-md bg-n-alpha-2 px-1.5 py-0.5 text-xs text-n-slate-12"
              >
                {{ link.origem }}
              </span>
              <div v-if="link.campaign_name" class="text-n-slate-12 mt-1">
                {{ link.campaign_name }}
              </div>
            </td>
            <td class="py-3 pr-3 font-mono text-xs text-n-blue-11 break-all">
              {{ displayUrl(link.url) }}
            </td>
            <td class="py-3 pr-3 text-right font-medium">
              {{ link.clicks_count }}
            </td>
            <td class="py-3 pr-3 text-right font-medium">
              {{ link.conversations_count }}
            </td>
            <td class="py-3 whitespace-nowrap text-right">
              <div class="flex justify-end gap-2">
                <button
                  type="button"
                  class="rounded border border-n-strong px-2 py-1 text-xs text-n-slate-12"
                  @click="copyLink(link)"
                >
                  {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.COPY') }}
                </button>
                <button
                  type="button"
                  class="text-xs text-n-slate-11 hover:text-n-slate-12"
                  @click="startEdit(link)"
                >
                  {{ t('MARKETING_ANALYTICS.EDIT') }}
                </button>
                <button
                  v-if="link.active"
                  type="button"
                  class="text-xs text-n-ruby-10 hover:underline"
                  @click="deactivate(link)"
                >
                  {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.DEACTIVATE') }}
                </button>
                <button
                  v-else
                  type="button"
                  class="text-xs text-n-slate-11 hover:text-n-slate-12"
                  @click="reactivate(link)"
                >
                  {{ t('MARKETING_ANALYTICS.TRACKED_LINKS.REACTIVATE') }}
                </button>
              </div>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </section>
</template>
