<script setup>
import EmptyState from 'dashboard/components-next/empty-state/EmptyState.vue';
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { picoSearch } from '@scmmishra/pico-search';

import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Spinner from 'shared/components/Spinner.vue';
import StatusBadge from './components/StatusBadge.vue';
import TemplateQualityBadge from 'dashboard/components-next/whatsapp/TemplateQualityBadge.vue';
import { templateScore } from 'dashboard/helper/templateQuality';
import TemplateDetailDrawer from './components/TemplateDetailDrawer.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import KitTab from './components/KitTab.vue';

import MetaTemplatesAPI from 'dashboard/api/metaTemplates';
import { takeWriteSeed } from './writeSeed';
import { rememberInbox, rememberedInbox } from './rememberedInbox';

const { t } = useI18n();
const store = useStore();
const route = useRoute();
const router = useRouter();

// Only manager and administrator can create templates on Meta. Agents
// stay on the read-only view — matches MetaTemplatePolicy#create?.
const currentRole = useMapGetter('getCurrentRole');
const canCreateTemplate = computed(() =>
  ['administrator', 'manager'].includes(currentRole.value)
);

// Cloud WhatsApp inbox universe. Comes from the already-hydrated
// inboxes store — if a user reaches this page directly without inboxes
// loaded (deep link), we dispatch once on mount.
const inboxes = useMapGetter('inboxes/getInboxes');
const cloudInboxes = computed(() =>
  inboxes.value.filter(
    inbox =>
      inbox.channel_type === 'Channel::Whatsapp' &&
      inbox.provider === 'whatsapp_cloud'
  )
);

const selectedInboxId = ref(null);
const templates = ref([]);
const lastSyncedAt = ref(null);
// Only flip to true while a template fetch is actually in flight.
// The "waiting for inboxes to load" state is expressed by
// `inboxesResolved` below and rolled into the `is-loading` prop —
// coupling loading to the fetch flow means an early-return in
// fetchTemplates (no selectedInboxId yet) can't leave the spinner
// stuck forever, which is what happened on hard refreshes when the
// initial value was `ref(true)`.
const loading = ref(false);
const syncing = ref(false);
// Tracks whether the inbox store has been resolved at least once in this
// session. Without this we cannot tell "no Cloud inbox exists" apart
// from "inbox store hasn't been fetched yet"; the empty state used to
// render immediately on mount with `cloudInboxes.length === 0` and
// stayed stuck if the store fetch happened later or failed silently.
const inboxesResolved = ref(inboxes.value.length > 0);
const search = ref('');
const statusFilter = ref('ALL');
const categoryFilter = ref('ALL');
const qualityFilter = ref('ALL');
const selectedTemplate = ref(null);
const drawerOpen = ref(false);

// Tab 0 lists the WABA's templates; tab 1 is the Auris kit.
const activeTab = ref(0);
const isKitTab = computed(() => activeTab.value === 1);
const tabs = computed(() => [
  { label: t('META_TEMPLATES.TABS.TEMPLATES') },
  { label: t('META_TEMPLATES.TABS.KIT') },
]);
const onTabChanged = tab => {
  activeTab.value = tabs.value.findIndex(item => item.label === tab.label);
};
const kitReloadKey = ref(0);

const STATUS_OPTIONS = [
  'ALL',
  'APPROVED',
  'PENDING',
  'REJECTED',
  'PAUSED',
  'DISABLED',
  'IN_APPEAL',
];
const CATEGORY_OPTIONS = ['ALL', 'MARKETING', 'UTILITY', 'AUTHENTICATION'];
const QUALITY_OPTIONS = ['ALL', 'GREEN', 'YELLOW', 'RED', 'UNKNOWN'];

// Client-side filter chain: status → category → free-text search on
// name. The API returns everything in one go so all filtering stays
// local — Meta template catalogs are small enough (dozens, not
// thousands) that this is fine.
const filteredTemplates = computed(() => {
  let list = templates.value;

  if (statusFilter.value !== 'ALL') {
    list = list.filter(
      t2 => (t2.status || '').toUpperCase() === statusFilter.value
    );
  }
  if (categoryFilter.value !== 'ALL') {
    list = list.filter(
      t2 => (t2.category || '').toUpperCase() === categoryFilter.value
    );
  }
  if (qualityFilter.value !== 'ALL') {
    list = list.filter(t2 => templateScore(t2) === qualityFilter.value);
  }
  if (search.value.trim()) {
    list = picoSearch(list, search.value.trim(), ['name', 'language']);
  }
  return list;
});

// Once per inbox per session we auto-fire a sync when the local cache
// looks stale enough that the operator would land on an empty page
// (never synced, or last sync older than 24h). The 5-min background
// scheduler still handles fresh-enough inboxes; this only saves the
// operator from watching an empty screen and clicking Sincronizar
// themselves. Set-based so re-selecting the same inbox on the same
// session doesn't retrigger — filters, drawer opens, etc. leave this
// alone.
const AUTO_SYNC_STALE_MS = 24 * 60 * 60 * 1000;
const autoSyncedInboxes = ref(new Set());

const shouldAutoSync = () => {
  if (templates.value.length > 0) return false;
  if (autoSyncedInboxes.value.has(selectedInboxId.value)) return false;
  if (!lastSyncedAt.value) return true;
  const lastSyncMs = new Date(lastSyncedAt.value).getTime();
  if (Number.isNaN(lastSyncMs)) return true;
  return Date.now() - lastSyncMs > AUTO_SYNC_STALE_MS;
};

const runSync = async ({ silent = false } = {}) => {
  if (!selectedInboxId.value || syncing.value) return;
  syncing.value = true;
  try {
    const { data } = await MetaTemplatesAPI.sync({
      inboxId: selectedInboxId.value,
    });
    templates.value = data.templates || [];
    lastSyncedAt.value = data.last_synced_at;
    kitReloadKey.value += 1;
    if (!silent) useAlert(t('META_TEMPLATES.SYNC.SUCCESS'));
  } catch (err) {
    // Auto-sync stays quiet on failure too — the 5-min background scheduler
    // will retry, and the user can still hit Sincronizar to see the error.
    if (!silent) {
      useAlert(err?.response?.data?.error || t('META_TEMPLATES.SYNC.FAILED'));
    }
  } finally {
    syncing.value = false;
  }
};

const fetchTemplates = async () => {
  if (!selectedInboxId.value) {
    loading.value = false;
    return;
  }

  // If we just came back from New/Edit, the write response is the most
  // authoritative view of the list we have. Use it verbatim and SKIP
  // the subsequent GET — in production we're seeing GETs return a
  // pre-write snapshot even after the write persisted (Meta's list
  // eventual consistency, a webhook-triggered background sync, some
  // read-vs-write visibility quirk on the hmlg deploy). Trying to
  // reconcile with a stale server response only regresses the UI.
  // The next real fetch (switch inbox, click Sincronizar, revisit
  // page) picks up whatever the server has by then.
  const seed = takeWriteSeed(selectedInboxId.value);
  if (seed) {
    templates.value = seed.templates || [];
    lastSyncedAt.value = seed.lastSyncedAt;
    loading.value = false;
    return;
  }

  loading.value = true;
  try {
    const { data } = await MetaTemplatesAPI.fetch({
      inboxId: selectedInboxId.value,
    });
    templates.value = data.templates || [];
    lastSyncedAt.value = data.last_synced_at;
  } catch (err) {
    useAlert(
      err?.response?.data?.error || t('META_TEMPLATES.ERRORS.FETCH_FAILED')
    );
    templates.value = [];
  } finally {
    loading.value = false;
  }

  if (shouldAutoSync()) {
    autoSyncedInboxes.value.add(selectedInboxId.value);
    await runSync({ silent: true });
  }
};

const openDetail = template => {
  selectedTemplate.value = template;
  drawerOpen.value = true;
};

const openKitTemplate = templateId => {
  const template = templates.value.find(
    item => String(item.id) === String(templateId)
  );
  if (template) openDetail(template);
};

const closeDetail = () => {
  drawerOpen.value = false;
  selectedTemplate.value = null;
};

// Edit flow: drawer emits `edit` → we push to the edit route with the
// selected inbox in the query so the edit page knows which cache to
// resolve the template against.
const editTemplate = template => {
  closeDetail();
  router.push({
    name: 'meta_templates_edit',
    params: { id: template.id },
    query: { inbox_id: selectedInboxId.value },
  });
};

// Delete flow: drawer emits `delete` → we cache the target and open a
// confirm dialog. The dialog's `confirm` calls the API, refreshes the
// cached list from the response, and closes both surfaces.
const deleteDialogRef = ref(null);
const templateToDelete = ref(null);
const deleting = ref(false);

const requestDelete = template => {
  templateToDelete.value = template;
  deleteDialogRef.value?.open();
};

const confirmDelete = async () => {
  if (!templateToDelete.value || deleting.value) return;
  deleting.value = true;
  try {
    const { data } = await MetaTemplatesAPI.delete({
      inboxId: selectedInboxId.value,
      templateId: templateToDelete.value.id,
    });
    templates.value = data.templates || [];
    lastSyncedAt.value = data.last_synced_at;
    useAlert(t('META_TEMPLATES.DELETE.SUCCESS'));
    closeDetail();
    templateToDelete.value = null;
  } catch (err) {
    const data = err?.response?.data || {};
    const details = data.details ? ` (${data.details})` : '';
    useAlert((data.error || t('META_TEMPLATES.DELETE.FAILED')) + details);
  } finally {
    deleting.value = false;
    deleteDialogRef.value?.close();
  }
};

const formatDate = iso => {
  if (!iso) return '—';
  try {
    return new Date(iso).toLocaleString();
  } catch (_e) {
    return iso;
  }
};

// Auto-select an inbox when the list resolves: the one remembered in this
// browser (last picked here, or last written to on New/Edit), else the
// first Cloud inbox. If the user only has one, they never see the dropdown
// as a "picker" — it just stays there as a label. When cloudInboxes is
// empty (should not happen because the sidebar gate hides the menu, but
// handles the race where inboxes are still loading), the empty state below
// takes over.
watch(
  cloudInboxes,
  next => {
    if (selectedInboxId.value || next.length === 0) return;
    const remembered = rememberedInbox(route.params.accountId);
    selectedInboxId.value = next.some(inbox => inbox.id === remembered)
      ? remembered
      : next[0].id;
  },
  { immediate: true }
);

// The sidebar (or any other page mounted before us) may have already
// hydrated the inbox store — treat that as "resolved" too, so we don't
// wait on the onMounted dispatch just to flip the flag.
watch(
  () => inboxes.value.length,
  count => {
    if (count > 0) inboxesResolved.value = true;
  },
  { immediate: true }
);

// `immediate: true` — the cloudInboxes watcher above (also immediate)
// can synchronously set selectedInboxId during setup when inboxes are
// already hydrated (e.g. the sidebar loaded them). By the time THIS
// watcher is created, selectedInboxId is no longer null but its "old"
// value from this watcher's perspective is the current value — without
// immediate, no callback ever fires and fetchTemplates never runs,
// leaving the page stuck on the loading spinner.
watch(
  selectedInboxId,
  inboxId => {
    if (inboxId) rememberInbox(route.params.accountId, inboxId);
    templates.value = [];
    lastSyncedAt.value = null;
    fetchTemplates();
  },
  { immediate: true }
);

onMounted(async () => {
  if (!inboxes.value.length) {
    try {
      await store.dispatch('inboxes/get');
    } finally {
      inboxesResolved.value = true;
      // If the store fetch resolved with no inboxes at all, stop the
      // initial loading spinner — otherwise fetchTemplates never fires
      // (no selectedInboxId) and the operator stares at a spinner
      // forever. The `no-records-found` branch takes over from here.
      if (!inboxes.value.length) loading.value = false;
    }
  }
});
</script>

<template>
  <SettingsLayout
    :no-records-found="inboxesResolved && cloudInboxes.length === 0"
    :no-records-message="t('META_TEMPLATES.EMPTY.NO_CLOUD_INBOX')"
    :is-loading="!inboxesResolved || (loading && templates.length === 0)"
    :loading-message="t('META_TEMPLATES.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        :title="t('META_TEMPLATES.HEADER.TITLE')"
        :description="t('META_TEMPLATES.HEADER.DESCRIPTION')"
      />
    </template>

    <template #body>
      <div class="grid gap-4">
        <TabBar
          :tabs="tabs"
          :initial-active-tab="activeTab"
          class="w-fit"
          @tab-changed="onTabChanged"
        />

        <!-- Filter row: match the styling used across settings/reports so
             every field (selects and search input) sits on the same
             baseline. Native selects get the same outline/rounded-lg/
             bg-alpha treatment the design system uses elsewhere. -->
        <div class="flex flex-wrap items-end gap-3 justify-between">
          <div class="flex flex-wrap items-end gap-3">
            <label class="flex flex-col gap-1 text-xs text-n-slate-11">
              {{ t('META_TEMPLATES.FILTERS.INBOX') }}
              <select
                v-model="selectedInboxId"
                class="bg-n-surface-1 outline outline-1 outline-n-strong rounded-control pl-3 pr-9 h-10 text-sm text-n-slate-12 focus:outline-2 focus:outline-n-ring min-w-64"
              >
                <option
                  v-for="inbox in cloudInboxes"
                  :key="inbox.id"
                  :value="inbox.id"
                >
                  {{ inbox.name }}
                </option>
              </select>
            </label>
            <template v-if="!isKitTab">
              <label class="flex flex-col gap-1 text-xs text-n-slate-11">
                {{ t('META_TEMPLATES.FILTERS.STATUS') }}
                <select
                  v-model="statusFilter"
                  class="bg-n-surface-1 outline outline-1 outline-n-strong rounded-control pl-3 pr-9 h-10 text-sm text-n-slate-12 focus:outline-2 focus:outline-n-ring min-w-40"
                >
                  <option v-for="s in STATUS_OPTIONS" :key="s" :value="s">
                    {{ t(`META_TEMPLATES.STATUS.${s}`, s) }}
                  </option>
                </select>
              </label>
              <label class="flex flex-col gap-1 text-xs text-n-slate-11">
                {{ t('META_TEMPLATES.FILTERS.CATEGORY') }}
                <select
                  v-model="categoryFilter"
                  class="bg-n-surface-1 outline outline-1 outline-n-strong rounded-control pl-3 pr-9 h-10 text-sm text-n-slate-12 focus:outline-2 focus:outline-n-ring min-w-44"
                >
                  <option v-for="c in CATEGORY_OPTIONS" :key="c" :value="c">
                    {{ t(`META_TEMPLATES.CATEGORY.${c}`, c) }}
                  </option>
                </select>
              </label>
              <label class="flex flex-col gap-1 text-xs text-n-slate-11">
                {{ t('META_TEMPLATES.FILTERS.QUALITY') }}
                <select
                  v-model="qualityFilter"
                  class="bg-n-surface-1 outline outline-1 outline-n-strong rounded-control pl-3 pr-9 h-10 text-sm text-n-slate-12 focus:outline-2 focus:outline-n-ring min-w-44"
                >
                  <option v-for="q in QUALITY_OPTIONS" :key="q" :value="q">
                    {{ t(`META_TEMPLATES.QUALITY.${q}`) }}
                  </option>
                </select>
              </label>
              <!-- Native input with the exact same class shape used on the
                 three selects. The Chatwoot `<Input>` component wraps
                 itself in an extra flex container that adds spacing and
                 pushes the field below the row baseline; the raw `<input>`
                 with identical classes lines up pixel-for-pixel. -->
              <label class="flex flex-col gap-1 text-xs text-n-slate-11">
                {{ t('META_TEMPLATES.FILTERS.SEARCH') }}
                <input
                  v-model="search"
                  type="text"
                  class="bg-n-surface-1 outline outline-1 outline-n-strong rounded-control px-3 h-10 text-sm text-n-slate-12 focus:outline-2 focus:outline-n-ring placeholder:text-n-slate-10 min-w-64"
                  :placeholder="t('META_TEMPLATES.FILTERS.SEARCH_PLACEHOLDER')"
                />
              </label>
            </template>
          </div>
          <div class="flex items-center gap-2">
            <span v-if="lastSyncedAt" class="text-xs text-n-slate-11">
              {{ t('META_TEMPLATES.LAST_SYNCED') }}
              {{ formatDate(lastSyncedAt) }}
            </span>
            <Button
              sm
              faded
              slate
              :disabled="syncing || !selectedInboxId"
              @click="() => runSync()"
            >
              <Spinner v-if="syncing" class="!w-4 !h-4 !p-0" />
              <span v-else>{{ t('META_TEMPLATES.SYNC.BUTTON') }}</span>
            </Button>
            <Button
              v-if="canCreateTemplate"
              sm
              solid
              blue
              :label="t('META_TEMPLATES.NEW.CTA')"
              @click="
                router.push({
                  name: 'meta_templates_new',
                  query: { inbox_id: selectedInboxId },
                })
              "
            />
          </div>
        </div>

        <KitTab
          v-if="isKitTab"
          :inbox-id="selectedInboxId"
          :can-create="canCreateTemplate"
          :reload-key="kitReloadKey"
          @open-template="openKitTemplate"
        />

        <!-- Table -->
        <EmptyState
          v-else-if="!loading && filteredTemplates.length === 0"
          :title="
            templates.length === 0
              ? t('META_TEMPLATES.EMPTY.NO_TEMPLATES')
              : t('META_TEMPLATES.EMPTY.NO_MATCH')
          "
          :icon="
            templates.length === 0 ? 'i-lucide-file-text' : 'i-lucide-search-x'
          "
          class="rounded-card border border-n-weak py-12"
        />

        <div v-else class="border border-n-weak rounded-card overflow-hidden">
          <table class="w-full text-sm">
            <thead class="bg-n-slate-2/70 text-n-slate-11">
              <tr>
                <th
                  class="h-10 px-4 text-start align-middle text-xs font-semibold uppercase tracking-wide"
                >
                  {{ t('META_TEMPLATES.TABLE.NAME') }}
                </th>
                <th
                  class="h-10 px-4 text-start align-middle text-xs font-semibold uppercase tracking-wide"
                >
                  {{ t('META_TEMPLATES.TABLE.CATEGORY') }}
                </th>
                <th
                  class="h-10 px-4 text-start align-middle text-xs font-semibold uppercase tracking-wide"
                >
                  {{ t('META_TEMPLATES.TABLE.LANGUAGE') }}
                </th>
                <th
                  class="h-10 px-4 text-start align-middle text-xs font-semibold uppercase tracking-wide"
                >
                  {{ t('META_TEMPLATES.TABLE.STATUS') }}
                </th>
                <th
                  class="h-10 px-4 text-start align-middle text-xs font-semibold uppercase tracking-wide"
                >
                  {{ t('META_TEMPLATES.TABLE.QUALITY') }}
                </th>
              </tr>
            </thead>
            <tbody class="divide-y divide-n-weak">
              <tr
                v-for="template in filteredTemplates"
                :key="`${template.id || template.name}-${template.language}`"
                class="transition-colors hover:bg-n-blue-3/50 cursor-pointer text-n-slate-12"
                @click="openDetail(template)"
              >
                <td class="px-4 py-3 font-medium">
                  {{ template.name }}
                </td>
                <td class="px-4 py-3 text-n-slate-11">
                  {{ template.category }}
                </td>
                <td class="px-4 py-3 text-n-slate-11">
                  {{ template.language }}
                </td>
                <td class="px-4 py-3">
                  <StatusBadge :status="template.status" />
                </td>
                <td class="px-4 py-3">
                  <TemplateQualityBadge :template="template" score-only />
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      <TemplateDetailDrawer
        :template="selectedTemplate"
        :inbox-id="selectedInboxId"
        :open="drawerOpen"
        :deleting="deleting"
        @close="closeDetail"
        @delete="requestDelete"
        @edit="editTemplate"
      />

      <Dialog
        ref="deleteDialogRef"
        type="alert"
        :title="t('META_TEMPLATES.DELETE.TITLE')"
        :description="
          templateToDelete
            ? t('META_TEMPLATES.DELETE.DESCRIPTION', {
                name: templateToDelete.name,
              })
            : ''
        "
        :confirm-button-label="t('META_TEMPLATES.DELETE.CONFIRM')"
        :is-loading="deleting"
        :disable-confirm-button="deleting"
        @confirm="confirmDelete"
      />
    </template>
  </SettingsLayout>
</template>
