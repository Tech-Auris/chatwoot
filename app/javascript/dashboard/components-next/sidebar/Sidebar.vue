<script setup>
import { h, computed, onMounted, watch } from 'vue';
import {
  provideSidebarContext,
  useSidebarLayout,
  useRouteSidebarCollapse,
  isMenuItemActive,
} from './provider';
import { useAccount } from 'dashboard/composables/useAccount';
import { useKbd } from 'dashboard/composables/utils/useKbd';
import { useMapGetter } from 'dashboard/composables/store';
import { useStore } from 'vuex';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useSidebarKeyboardShortcuts } from './useSidebarKeyboardShortcuts';
import { useTicketApproval } from 'dashboard/components-next/feedback/useTicketApproval';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { useWindowSize } from '@vueuse/core';

import SidebarGroup from './SidebarGroup.vue';
import SidebarPanel from './SidebarPanel.vue';
import SidebarChangelogCard from './SidebarChangelogCard.vue';
import SidebarChangelogButton from './SidebarChangelogButton.vue';
import ChannelLeaf from './ChannelLeaf.vue';
import ChannelIcon from 'next/icon/ChannelIcon.vue';
import Logo from 'next/icon/Logo.vue';
import ComposeConversation from 'dashboard/components-next/NewConversation/ComposeConversation.vue';
import {
  SIDEBAR_SORT_SECTIONS,
  getSidebarSortOptions,
  resolveSidebarSort,
  sortSidebarItems,
} from 'dashboard/helper/sidebarSort';

const props = defineProps({
  isMobileSidebarOpen: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits([
  'closeKeyShortcutModal',
  'openKeyShortcutModal',
  'closeMobileSidebar',
]);

const { accountScopedRoute, isOnChatwootCloud } = useAccount();
const store = useStore();
const searchShortcut = useKbd([`$mod`, 'k']);
const { t } = useI18n();

const isACustomBrandedInstance = useMapGetter(
  'globalConfig/isACustomBrandedInstance'
);

const { width: windowWidth } = useWindowSize();
const isMobile = computed(() => windowWidth.value < 768);

const accountId = useMapGetter('getCurrentAccountId');
const currentUserId = useMapGetter('getCurrentUserID');
const isFeatureEnabledonAccount = useMapGetter(
  'accounts/isFeatureEnabledonAccount'
);
const accountGetter = useMapGetter('accounts/getAccount');

// The professional login (role `professional`) has a lean menu of its own: Minha
// agenda, Meus pacientes and Meu perfil, and none of the conversation data below.
const currentRole = useMapGetter('getCurrentRole');
const isProfessionalLogin = computed(
  () => currentRole.value === 'professional'
);

const hasAdvancedAssignment = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.ADVANCED_ASSIGNMENT
  );
});

const isFunnelEnabled = computed(
  () => accountGetter.value(accountId.value)?.funnel_enabled !== false
);

// ClickUp integration is only "wired up" when both the API key AND the
// webhook are configured. Falsey/missing hides the "Meus Tickets" item
// so the operator does not open dead-end tickets that never sync back.
const isClickupIntegrationEnabled = computed(
  () =>
    accountGetter.value(accountId.value)?.clickup_integration_enabled === true
);
// Approvers also count the tickets waiting for their approval on the menu.
const { canApprove: canApproveTickets } = useTicketApproval();

// Both menu flags default to false at the database level. Treat any
// non-true value as "hidden" so a missing key in the cached account payload
// behaves the same way an explicit `false` would.
const isInboxMenuEnabled = computed(
  () => accountGetter.value(accountId.value)?.inbox_view_menu_enabled === true
);
const isHelpCenterMenuEnabled = computed(
  () => accountGetter.value(accountId.value)?.help_center_menu_enabled === true
);
const isCampaignsLiveChatMenuEnabled = computed(
  () =>
    accountGetter.value(accountId.value)?.campaigns_live_chat_menu_enabled ===
    true
);
const isCampaignsSmsMenuEnabled = computed(
  () =>
    accountGetter.value(accountId.value)?.campaigns_sms_menu_enabled === true
);
const isVirtualClinicEnabled = computed(
  () => accountGetter.value(accountId.value)?.virtual_clinic_enabled === true
);
// Prontuário → Agenda shows for every account with the Prontuário menu (read from
// its ERP or calendar, or else the AI's bookings).
const isAgendaEnabled = computed(
  () => accountGetter.value(accountId.value)?.agenda_enabled === true
);
// Configurações › Clínica opens once the clinic's data moved off the Dashboard.
const isClinicSettingsEnabled = computed(
  () =>
    accountGetter.value(accountId.value)?.internal_onboarding_migrated === true
);
// Free accounts (no Prontuário Auris, `erp_enabled` off) see its other screens
// with a padlock; on the Padrão plan they show once each screen is ready.
const isErpEnabled = computed(
  () => accountGetter.value(accountId.value)?.erp_enabled === true
);
const medicalRecordItem = computed(() => ({
  name: 'Management Medical Record',
  label: t('SIDEBAR.MANAGEMENT_MEDICAL_RECORD'),
  icon: 'i-lucide-file-heart',
  locked: !isErpEnabled.value,
  to: accountScopedRoute('management_medical_record'),
  activeOn: ['management_medical_record'],
}));
const proposalsItem = computed(() => ({
  name: 'Management Proposals',
  label: t('SIDEBAR.MANAGEMENT_PROPOSALS'),
  icon: 'i-lucide-file-text',
  locked: !isErpEnabled.value,
  to: accountScopedRoute('management_proposals'),
  activeOn: ['management_proposals', 'management_proposal_show'],
}));
const financialItem = computed(() => ({
  name: 'Management Financial',
  label: t('SIDEBAR.MANAGEMENT_FINANCIAL'),
  icon: 'i-lucide-wallet',
  locked: !isErpEnabled.value,
  to: accountScopedRoute('management_financial'),
  activeOn: ['management_financial'],
}));
const isSettingsMacrosMenuEnabled = computed(
  () =>
    accountGetter.value(accountId.value)?.settings_macros_menu_enabled === true
);
const isFlowBuilderEnabled = computed(() =>
  isFeatureEnabledonAccount.value(accountId.value, FEATURE_FLAGS.FLOW_BUILDER)
);
// Fluxos replaced the Automations: once no standalone rule is left the menu goes (the route stays).
const areAutomationsRetired = computed(
  () => accountGetter.value(accountId.value)?.automations_retired === true
);

const hasConversationUnreadCounts = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.CONVERSATION_UNREAD_COUNTS
  );
});

const fetchConversationUnreadCounts = ([currentAccountId, isEnabled]) => {
  if (!currentAccountId || isProfessionalLogin.value) return;

  if (!isEnabled) {
    store.dispatch('conversationUnreadCounts/clear');
    return;
  }

  store.dispatch('conversationUnreadCounts/get');
};

const fetchSidebarSortPreferences = ([currentAccountId, userId]) => {
  if (!currentAccountId || !userId || isProfessionalLogin.value) return;
  store.dispatch('sidebarSortPreferences/initialize');
};

const toggleShortcutModalFn = show => {
  if (show) {
    emit('openKeyShortcutModal');
  } else {
    emit('closeKeyShortcutModal');
  }
};

const route = useRoute();
const router = useRouter();

const { isPanelOpen, isRailExpanded, setPanelOpen, togglePanel, toggleRail } =
  useSidebarLayout();

useRouteSidebarCollapse({ route, isPanelOpen, isMobile });

useSidebarKeyboardShortcuts(toggleShortcutModalFn, togglePanel);

// The drawer on mobile always shows the compact rail next to the panel.
const showRailLabels = computed(() => !isMobile.value && isRailExpanded.value);
const railWidth = computed(() => (showRailLabels.value ? 216 : 66));

const onRailDoubleClick = event => {
  if (isMobile.value || event.target.closest('a, button')) return;
  toggleRail();
};

const inboxes = useMapGetter('inboxes/getInboxes');
// Meta Templates only makes sense when the account is actually running a
// WhatsApp Cloud (Meta official API) inbox — Baileys inboxes don't have
// the WABA / template-approval concept. The gate hides the sidebar entry
// entirely for accounts without at least one Cloud inbox so the menu
// stays uncluttered.
const hasCloudWhatsappInbox = computed(() =>
  inboxes.value.some(
    inbox =>
      inbox.channel_type === 'Channel::Whatsapp' &&
      inbox.provider === 'whatsapp_cloud'
  )
);
const labels = useMapGetter('labels/getLabelsOnSidebar');
const dashboardApps = useMapGetter('dashboardApps/getAppsOnSidebar');
const unseenMentionsCount = useMapGetter('unseenMentions/getCount');
const allUnreadCount = useMapGetter(
  'conversationUnreadCounts/getAllUnreadCount'
);
const getInboxUnreadCount = useMapGetter(
  'conversationUnreadCounts/getInboxUnreadCount'
);
const getLabelUnreadCount = useMapGetter(
  'conversationUnreadCounts/getLabelUnreadCount'
);
const getTeamUnreadCount = useMapGetter(
  'conversationUnreadCounts/getTeamUnreadCount'
);
const teams = useMapGetter('teams/getMyTeams');
const contactCustomViews = useMapGetter('customViews/getContactCustomViews');
const conversationCustomViews = useMapGetter(
  'customViews/getConversationCustomViews'
);
const getSidebarSectionSort = useMapGetter(
  'sidebarSortPreferences/getSectionSort'
);

onMounted(() => {
  if (isProfessionalLogin.value) return;
  store.dispatch('labels/get');
  store.dispatch('inboxes/get');
  store.dispatch('notifications/unReadCount');
  store.dispatch('unseenMentions/get');
  store.dispatch('teams/get');
  store.dispatch('attributes/get');
  store.dispatch('customViews/get', 'conversation');
  store.dispatch('customViews/get', 'contact');
  store.dispatch('dashboardApps/get');
});

// The AI team alerts (Clínica virtual) for the menu badge: administrators
// and managers only, like the alerts themselves.
watch(
  [accountId, isVirtualClinicEnabled, currentRole],
  () => {
    if (
      isVirtualClinicEnabled.value &&
      ['administrator', 'manager'].includes(currentRole.value)
    ) {
      store.dispatch('virtualClinic/fetchAlertCounts').catch(() => {});
    } else {
      store.dispatch('virtualClinic/setAlertCounts', {});
    }
  },
  { immediate: true }
);

watch(
  [accountId, isClickupIntegrationEnabled, canApproveTickets],
  () => {
    if (isClickupIntegrationEnabled.value && canApproveTickets.value) {
      store.dispatch('tickets/fetchPendingCount').catch(() => {});
    }
  },
  { immediate: true }
);

watch([accountId, hasConversationUnreadCounts], fetchConversationUnreadCounts, {
  immediate: true,
});

watch([accountId, currentUserId], fetchSidebarSortPreferences, {
  immediate: true,
});

const getSortOptionsForSection = section =>
  getSidebarSortOptions(section, {
    hasUnreadCounts: hasConversationUnreadCounts.value,
  });

const getSortForSection = section =>
  resolveSidebarSort(section, getSidebarSectionSort.value(section), {
    hasUnreadCounts: hasConversationUnreadCounts.value,
  });

const updateSortPreference = (section, sortBy) => {
  store.dispatch('sidebarSortPreferences/setSectionSort', {
    section,
    sortBy,
  });
};

const buildSortConfig = section => ({
  sortOptions: getSortOptionsForSection(section),
  activeSort: getSortForSection(section),
  onSortChange: sortBy => updateSortPreference(section, sortBy),
});

const sortedFolders = computed(() =>
  sortSidebarItems(conversationCustomViews.value, {
    sortBy: getSortForSection(SIDEBAR_SORT_SECTIONS.FOLDERS),
    labelKey: view => view.name,
  })
);

const sortedTeams = computed(() =>
  sortSidebarItems(teams.value, {
    sortBy: getSortForSection(SIDEBAR_SORT_SECTIONS.TEAMS),
    labelKey: team => team.name,
    unreadCountKey: team => getTeamUnreadCount.value(team.id),
  })
);

const sortedInboxes = computed(() =>
  sortSidebarItems(inboxes.value, {
    sortBy: getSortForSection(SIDEBAR_SORT_SECTIONS.CHANNELS),
    labelKey: inbox => inbox.name,
    unreadCountKey: inbox => getInboxUnreadCount.value(inbox.id),
  })
);

const sortedLabels = computed(() =>
  sortSidebarItems(labels.value, {
    sortBy: getSortForSection(SIDEBAR_SORT_SECTIONS.LABELS),
    labelKey: label => label.title,
    unreadCountKey: label => getLabelUnreadCount.value(label.id),
  })
);

const closeMobileSidebar = () => {
  if (!props.isMobileSidebarOpen) return;
  emit('closeMobileSidebar');
};

const newReportRoutes = () => [
  {
    name: 'Reports Agent',
    label: t('SIDEBAR.REPORTS_AGENT'),
    to: accountScopedRoute('agent_reports_index'),
    activeOn: ['agent_reports_show'],
  },
  {
    name: 'Reports Label',
    label: t('SIDEBAR.REPORTS_LABEL'),
    to: accountScopedRoute('label_reports_index'),
  },
  {
    name: 'Reports Origem',
    label: t('SIDEBAR.REPORTS_ORIGEM'),
    to: accountScopedRoute('origem_reports_index'),
  },
  {
    name: 'Reports Inbox',
    label: t('SIDEBAR.REPORTS_INBOX'),
    to: accountScopedRoute('inbox_reports_index'),
    activeOn: ['inbox_reports_show'],
  },
  {
    name: 'Reports Team',
    label: t('SIDEBAR.REPORTS_TEAM'),
    to: accountScopedRoute('team_reports_index'),
    activeOn: ['team_reports_show'],
  },
];

const reportRoutes = computed(() => newReportRoutes());

const professionalMenuItems = computed(() => [
  {
    name: 'My Agenda',
    label: t('PROFESSIONAL_PORTAL.SIDEBAR.MY_AGENDA'),
    icon: 'i-lucide-calendar-days',
    to: accountScopedRoute('professional_my_agenda'),
    activeOn: ['professional_my_agenda'],
  },
  {
    name: 'My Patients',
    label: t('PROFESSIONAL_PORTAL.SIDEBAR.MY_PATIENTS'),
    icon: 'i-lucide-users',
    to: accountScopedRoute('professional_my_patients'),
    activeOn: ['professional_my_patients', 'professional_my_patient_show'],
  },
  {
    name: 'My Profile',
    label: t('PROFESSIONAL_PORTAL.SIDEBAR.MY_PROFILE'),
    icon: 'i-lucide-circle-user',
    to: accountScopedRoute('profile_settings_index'),
    activeOn: ['profile_settings_index', 'profile_settings_mfa'],
  },
]);

const menuItems = computed(() => {
  if (isProfessionalLogin.value) return professionalMenuItems.value;
  const items = [
    {
      name: 'Home',
      label: t('SIDEBAR.HOME_OVERVIEW'),
      icon: 'i-lucide-house',
      to: accountScopedRoute('home_overview'),
      activeOn: ['home_overview'],
    },
    ...(isVirtualClinicEnabled.value
      ? [
          {
            name: 'VirtualClinic',
            label: t('SIDEBAR.VIRTUAL_CLINIC'),
            icon: 'i-lucide-users',
            // Opens on the Equipe screen (the internal chat); the map is
            // the second view.
            to: accountScopedRoute('internal_chat_home'),
            activeOn: [
              'virtual_clinic_index',
              'internal_chat',
              'internal_chat_home',
              'internal_chat_channel',
              'internal_chat_dm',
              'internal_chat_thread',
              'internal_chat_drafts',
              'internal_chat_ai',
            ],
            getterKeys: {
              count: 'virtualClinic/getMenuBadge',
            },
            badgeVariant: 'brand',
          },
        ]
      : []),
    ...(isInboxMenuEnabled.value
      ? [
          {
            name: 'Inbox',
            label: t('SIDEBAR.INBOX'),
            icon: 'i-lucide-inbox',
            to: accountScopedRoute('inbox_view'),
            activeOn: ['inbox_view', 'inbox_view_conversation'],
            getterKeys: {
              count: 'notifications/getUnreadCount',
            },
          },
        ]
      : []),
    {
      name: 'Conversation',
      label: t('SIDEBAR.CONVERSATIONS'),
      icon: 'i-lucide-message-circle',
      children: [
        {
          name: 'All',
          label: t('SIDEBAR.ALL_CONVERSATIONS'),
          icon: 'i-lucide-inbox',
          badgeCount: allUnreadCount.value,
          activeOn: ['inbox_conversation'],
          to: accountScopedRoute('home'),
        },
        {
          name: 'Mentions',
          label: t('SIDEBAR.MENTIONED_CONVERSATIONS'),
          icon: 'i-lucide-at-sign',
          badgeCount: unseenMentionsCount.value,
          badgeVariant: 'brand',
          activeOn: ['conversation_through_mentions'],
          to: accountScopedRoute('conversation_mentions'),
        },
        {
          name: 'Participating',
          label: t('SIDEBAR.PARTICIPATING_CONVERSATIONS'),
          icon: 'i-lucide-user-round-check',
          activeOn: ['conversation_through_participating'],
          to: accountScopedRoute('conversation_participating'),
        },
        {
          name: 'Unattended',
          activeOn: ['conversation_through_unattended'],
          label: t('SIDEBAR.UNATTENDED_CONVERSATIONS'),
          // Balão com atenção — o relógio (clock-alert) dava colisão
          // visual com 'Agendadas' logo abaixo, que também é um relógio.
          icon: 'i-lucide-message-square-warning',
          to: accountScopedRoute('conversation_unattended'),
        },
        // Painel account-wide de mensagens agendadas — vive junto às
        // outras visões de "conversas com algo pendente" (Não atendidas,
        // Participando) em vez de num menu separado, para o operador
        // achar na primeira leitura do sidebar.
        {
          name: 'Scheduled',
          label: t('SIDEBAR.SCHEDULED_MESSAGES'),
          icon: 'i-lucide-clock',
          to: accountScopedRoute('scheduled_messages_index'),
        },
        {
          name: 'Folders',
          label: t('SIDEBAR.CUSTOM_VIEWS_FOLDER'),
          icon: 'i-lucide-folder',
          activeOn: ['conversations_through_folders'],
          ...buildSortConfig(SIDEBAR_SORT_SECTIONS.FOLDERS),
          collapsible: true,
          children: sortedFolders.value.map(view => ({
            name: `${view.name}-${view.id}`,
            label: view.name,
            to: accountScopedRoute('folder_conversations', { id: view.id }),
          })),
        },
        {
          name: 'Teams',
          label: t('SIDEBAR.TEAMS'),
          icon: 'i-lucide-users',
          activeOn: ['conversations_through_team'],
          ...buildSortConfig(SIDEBAR_SORT_SECTIONS.TEAMS),
          collapsible: true,
          children: sortedTeams.value.map(team => ({
            name: `${team.name}-${team.id}`,
            label: team.name,
            badgeCount: getTeamUnreadCount.value(team.id),
            to: accountScopedRoute('team_conversations', { teamId: team.id }),
          })),
        },
        {
          name: 'Channels',
          label: t('SIDEBAR.CHANNELS'),
          icon: 'i-lucide-mailbox',
          activeOn: ['conversation_through_inbox'],
          ...buildSortConfig(SIDEBAR_SORT_SECTIONS.CHANNELS),
          collapsible: true,
          children: sortedInboxes.value.map(inbox => ({
            name: `${inbox.name}-${inbox.id}`,
            label: inbox.name,
            badgeCount: getInboxUnreadCount.value(inbox.id),
            icon: h(ChannelIcon, { inbox, class: 'size-[16px]' }),
            to: accountScopedRoute('inbox_dashboard', { inbox_id: inbox.id }),
            component: leafProps =>
              h(ChannelLeaf, {
                label: leafProps.label,
                active: leafProps.active,
                inbox,
                badgeCount: leafProps.badgeCount,
              }),
          })),
        },
        {
          name: 'Labels',
          label: t('SIDEBAR.LABELS'),
          icon: 'i-lucide-tag',
          activeOn: ['conversations_through_label'],
          ...buildSortConfig(SIDEBAR_SORT_SECTIONS.LABELS),
          collapsible: true,
          children: sortedLabels.value.map(label => ({
            name: `${label.title}-${label.id}`,
            label: label.title,
            badgeCount: getLabelUnreadCount.value(label.id),
            icon: h('span', {
              class: `size-[8px] rounded-sm`,
              style: { backgroundColor: label.color },
            }),
            to: accountScopedRoute('label_conversations', {
              label: label.title,
            }),
          })),
        },
      ],
    },
    // On accounts with the Clínica virtual the chat lives inside it.
    ...(isVirtualClinicEnabled.value
      ? []
      : [
          {
            name: 'InternalChat',
            label: t('SIDEBAR.INTERNAL_CHAT'),
            icon: 'i-lucide-messages-square',
            to: accountScopedRoute('internal_chat_home'),
            activeOn: [
              'internal_chat',
              'internal_chat_home',
              'internal_chat_channel',
              'internal_chat_dm',
              'internal_chat_thread',
              'internal_chat_drafts',
            ],
            getterKeys: {
              count: 'internalChat/getUnreadCount',
            },
          },
        ]),
    ...(isClickupIntegrationEnabled.value
      ? [
          {
            name: 'Tickets',
            label: t('SIDEBAR.MY_TICKETS'),
            icon: 'i-lucide-flag',
            to: accountScopedRoute('tickets_index'),
            activeOn: ['tickets_index'],
            getterKeys: {
              count: canApproveTickets.value
                ? 'tickets/getApproverMenuCount'
                : 'tickets/getUnreadCount',
            },
          },
        ]
      : []),
    {
      name: 'Management',
      label: t('SIDEBAR.MANAGEMENT'),
      icon: 'i-lucide-briefcase-medical',
      children: [
        {
          name: 'Management Patients',
          label: t('SIDEBAR.MANAGEMENT_PATIENTS'),
          icon: 'i-lucide-users-round',
          to: accountScopedRoute('management_patients'),
          activeOn: [
            'management_patients',
            'management_patient_new',
            'management_patient_show',
          ],
        },
        ...(isAgendaEnabled.value
          ? [
              {
                name: 'Management Agenda',
                label: t('SIDEBAR.MANAGEMENT_AGENDA'),
                icon: 'i-lucide-calendar-days',
                to: accountScopedRoute('management_agenda'),
                activeOn: ['management_agenda'],
              },
            ]
          : []),
        medicalRecordItem.value,
        proposalsItem.value,
        financialItem.value,
      ],
    },
    ...(isFunnelEnabled.value
      ? [
          {
            name: 'Funnel',
            label: t('SIDEBAR.FUNNEL'),
            icon: 'i-lucide-columns-3',
            to: accountScopedRoute('funnel_index'),
            activeOn: ['funnel_index'],
          },
        ]
      : []),
    {
      name: 'Contacts',
      label: t('SIDEBAR.CONTACTS'),
      icon: 'i-lucide-contact',
      children: [
        {
          name: 'All Contacts',
          label: t('SIDEBAR.ALL_CONTACTS'),
          to: accountScopedRoute(
            'contacts_dashboard_index',
            {},
            { page: 1, search: undefined }
          ),
          activeOn: ['contacts_dashboard_index', 'contacts_edit'],
        },
        {
          name: 'Active',
          label: t('SIDEBAR.ACTIVE'),
          to: accountScopedRoute('contacts_dashboard_active'),
          activeOn: ['contacts_dashboard_active'],
        },
        {
          name: 'Segments',
          icon: 'i-lucide-group',
          label: t('SIDEBAR.CUSTOM_VIEWS_SEGMENTS'),
          collapsible: true,
          children: contactCustomViews.value.map(view => ({
            name: `${view.name}-${view.id}`,
            label: view.name,
            to: accountScopedRoute(
              'contacts_dashboard_segments_index',
              { segmentId: view.id },
              { page: 1 }
            ),
            activeOn: [
              'contacts_dashboard_segments_index',
              'contacts_edit_segment',
            ],
          })),
        },
        {
          name: 'Tagged With',
          icon: 'i-lucide-tag',
          label: t('SIDEBAR.TAGGED_WITH'),
          collapsible: true,
          children: labels.value.map(label => ({
            name: `${label.title}-${label.id}`,
            label: label.title,
            icon: h('span', {
              class: `size-[8px] rounded-sm`,
              style: { backgroundColor: label.color },
            }),
            to: accountScopedRoute(
              'contacts_dashboard_labels_index',
              { label: label.title },
              { page: 1, search: undefined }
            ),
            activeOn: [
              'contacts_dashboard_labels_index',
              'contacts_edit_label',
            ],
          })),
        },
      ],
    },
    {
      name: 'Companies',
      label: t('SIDEBAR.COMPANIES'),
      icon: 'i-lucide-building-2',
      children: [
        {
          name: 'All Companies',
          label: t('SIDEBAR.ALL_COMPANIES'),
          to: accountScopedRoute(
            'companies_dashboard_index',
            {},
            { page: 1, search: undefined }
          ),
          activeOn: ['companies_dashboard_index', 'companies_dashboard_show'],
        },
      ],
    },
    {
      name: 'Reports',
      label: t('SIDEBAR.REPORTS'),
      icon: 'i-lucide-chart-spline',
      children: [
        {
          name: 'Report Overview',
          label: t('SIDEBAR.REPORTS_OVERVIEW'),
          to: accountScopedRoute('account_overview_reports'),
        },
        {
          name: 'Report Conversation',
          label: t('SIDEBAR.REPORTS_CONVERSATION'),
          to: accountScopedRoute('conversation_reports'),
        },
        ...reportRoutes.value,
        {
          name: 'Reports CSAT',
          label: t('SIDEBAR.CSAT'),
          to: accountScopedRoute('csat_reports'),
        },
        {
          name: 'Reports SLA',
          label: t('SIDEBAR.REPORTS_SLA'),
          to: accountScopedRoute('sla_reports'),
        },
        {
          name: 'Reports IA Human Distribution',
          label: t('SIDEBAR.REPORTS_IA_HUMAN_DISTRIBUTION'),
          to: accountScopedRoute('ia_human_distribution_report'),
        },
        {
          name: 'Reports Follow-up',
          label: t('SIDEBAR.REPORTS_FOLLOW_UP'),
          to: accountScopedRoute('follow_up_report'),
        },
        {
          name: 'Reports Appointments',
          label: t('SIDEBAR.REPORTS_APPOINTMENTS'),
          to: accountScopedRoute('appointments_report'),
        },
      ],
    },
    {
      name: 'Marketing',
      label: t('SIDEBAR.MARKETING'),
      icon: 'i-lucide-megaphone',
      children: [
        {
          name: 'WhatsApp',
          label: t('SIDEBAR.WHATSAPP'),
          to: accountScopedRoute('campaigns_whatsapp_index'),
        },
        ...(isCampaignsLiveChatMenuEnabled.value
          ? [
              {
                name: 'Live chat',
                label: t('SIDEBAR.LIVE_CHAT'),
                to: accountScopedRoute('campaigns_livechat_index'),
              },
            ]
          : []),
        ...(isCampaignsSmsMenuEnabled.value
          ? [
              {
                name: 'SMS',
                label: t('SIDEBAR.SMS'),
                to: accountScopedRoute('campaigns_sms_index'),
              },
            ]
          : []),
        ...(hasCloudWhatsappInbox.value
          ? [
              {
                name: 'Meta Templates',
                label: t('SIDEBAR.META_TEMPLATES'),
                to: accountScopedRoute('meta_templates_index'),
              },
            ]
          : []),
        {
          name: 'Pixel',
          label: t('SIDEBAR.PIXEL'),
          to: accountScopedRoute('marketing_settings_index'),
        },
        {
          name: 'Analytics',
          label: t('SIDEBAR.ANALYTICS'),
          to: accountScopedRoute('marketing_analytics_index'),
        },
        {
          name: 'Audiences',
          label: t('SIDEBAR.AUDIENCES'),
          to: accountScopedRoute('marketing_audiences_index'),
        },
      ],
    },
    // Mídia — hub central com todas as imagens, documentos e links que a
    // conta trocou nas conversas. Fica logo abaixo do Marketing porque é
    // um recurso operacional, não de configuração.
    {
      name: 'Media',
      label: t('SIDEBAR.MEDIA'),
      icon: 'i-lucide-image',
      to: accountScopedRoute('media_hub_index'),
    },
    ...(isHelpCenterMenuEnabled.value
      ? [
          {
            name: 'Portals',
            label: t('SIDEBAR.HELP_CENTER.TITLE'),
            icon: 'i-lucide-library-big',
            children: [
              {
                name: 'Articles',
                label: t('SIDEBAR.HELP_CENTER.ARTICLES'),
                activeOn: [
                  'portals_articles_index',
                  'portals_articles_new',
                  'portals_articles_edit',
                ],
                to: accountScopedRoute('portals_index', {
                  navigationPath: 'portals_articles_index',
                }),
              },
              {
                name: 'Categories',
                label: t('SIDEBAR.HELP_CENTER.CATEGORIES'),
                activeOn: [
                  'portals_categories_index',
                  'portals_categories_articles_index',
                  'portals_categories_articles_edit',
                ],
                to: accountScopedRoute('portals_index', {
                  navigationPath: 'portals_categories_index',
                }),
              },
              {
                name: 'Locales',
                label: t('SIDEBAR.HELP_CENTER.LOCALES'),
                activeOn: ['portals_locales_index'],
                to: accountScopedRoute('portals_index', {
                  navigationPath: 'portals_locales_index',
                }),
              },
              {
                name: 'Settings',
                label: t('SIDEBAR.HELP_CENTER.SETTINGS'),
                activeOn: ['portals_settings_index'],
                to: accountScopedRoute('portals_index', {
                  navigationPath: 'portals_settings_index',
                }),
              },
            ],
          },
        ]
      : []),
    {
      name: 'Settings',
      label: t('SIDEBAR.SETTINGS'),
      icon: 'i-lucide-bolt',
      children: [
        {
          name: 'Settings Account Settings',
          label: t('SIDEBAR.ACCOUNT_SETTINGS'),
          icon: 'i-lucide-briefcase',
          to: accountScopedRoute('general_settings_index'),
        },
        ...(isClinicSettingsEnabled.value
          ? [
              {
                name: 'Settings Clinic Overview',
                label: t('CLINIC_OVERVIEW.SIDEBAR'),
                icon: 'i-lucide-gauge',
                activeOn: ['clinic_overview_index'],
                to: accountScopedRoute('clinic_overview_index'),
              },
              {
                name: 'Settings Clinic',
                label: t('CLINIC_SETTINGS.SIDEBAR'),
                icon: 'i-lucide-hospital',
                to: accountScopedRoute('clinic_settings_index'),
              },
            ]
          : []),
        // {
        //   name: 'Settings Captain',
        //   label: t('SIDEBAR.CAPTAIN_AI'),
        //   icon: 'i-woot-captain',
        //   to: accountScopedRoute('captain_settings_index'),
        // },
        {
          name: 'Settings Agents',
          label: t('SIDEBAR.AGENTS'),
          icon: 'i-lucide-square-user',
          to: accountScopedRoute('agent_list'),
        },
        {
          name: 'Settings Access Profiles',
          label: t('SIDEBAR.ACCESS_PROFILES'),
          icon: 'i-lucide-shield-check',
          to: accountScopedRoute('access_profiles_list'),
        },
        {
          name: 'Settings Teams',
          label: t('SIDEBAR.TEAMS'),
          icon: 'i-lucide-users',
          activeOn: [
            'settings_teams_list',
            'settings_teams_new',
            'settings_teams_finish',
            'settings_teams_add_agents',
            'settings_teams_show',
            'settings_teams_edit',
            'settings_teams_edit_members',
            'settings_teams_edit_finish',
          ],
          to: accountScopedRoute('settings_teams_list'),
        },
        ...(hasAdvancedAssignment.value
          ? [
              {
                name: 'Settings Agent Assignment',
                label: t('SIDEBAR.AGENT_ASSIGNMENT'),
                icon: 'i-lucide-user-cog',
                activeOn: [
                  'assignment_policy_index',
                  'agent_assignment_policy_index',
                  'agent_assignment_policy_create',
                  'agent_assignment_policy_edit',
                  'agent_capacity_policy_index',
                  'agent_capacity_policy_create',
                  'agent_capacity_policy_edit',
                ],
                to: accountScopedRoute('assignment_policy_index'),
              },
            ]
          : []),
        {
          name: 'Settings Inboxes',
          label: t('SIDEBAR.INBOXES'),
          icon: 'i-lucide-inbox',
          activeOn: [
            'settings_inbox_list',
            'settings_inbox_show',
            'settings_inbox_new',
            'settings_inbox_finish',
            'settings_inboxes_page_channel',
            'settings_inboxes_add_agents',
          ],
          to: accountScopedRoute('settings_inbox_list'),
        },
        {
          name: 'Settings Labels',
          label: t('SIDEBAR.LABELS'),
          icon: 'i-lucide-tags',
          to: accountScopedRoute('labels_list'),
        },
        {
          name: 'Settings Custom Attributes',
          label: t('SIDEBAR.CUSTOM_ATTRIBUTES'),
          icon: 'i-lucide-code',
          to: accountScopedRoute('attributes_list'),
        },
        ...(areAutomationsRetired.value
          ? []
          : [
              {
                name: 'Settings Automation',
                label: t('SIDEBAR.AUTOMATION'),
                icon: 'i-lucide-repeat',
                to: accountScopedRoute('automation_list'),
              },
            ]),
        ...(isFlowBuilderEnabled.value
          ? [
              {
                name: 'Settings Flows',
                label: t('FLOWS.SIDEBAR'),
                icon: 'i-lucide-git-fork',
                activeOn: ['flows_list', 'flows_edit'],
                to: accountScopedRoute('flows_list'),
              },
            ]
          : []),
        ...(isSettingsMacrosMenuEnabled.value
          ? [
              {
                name: 'Settings Macros',
                label: t('SIDEBAR.MACROS'),
                icon: 'i-lucide-toy-brick',
                to: accountScopedRoute('macros_wrapper'),
              },
            ]
          : []),
        {
          name: 'Settings Canned Responses',
          label: t('SIDEBAR.CANNED_RESPONSES'),
          icon: 'i-lucide-message-square-quote',
          to: accountScopedRoute('canned_list'),
        },
        {
          name: 'Settings Integrations',
          label: t('SIDEBAR.INTEGRATIONS'),
          icon: 'i-lucide-blocks',
          to: accountScopedRoute('settings_applications'),
        },
        {
          name: 'Settings Activity Logs',
          label: t('SIDEBAR.ACTIVITY_LOGS'),
          icon: 'i-lucide-history',
          to: accountScopedRoute('activity_logs_index'),
        },
        {
          name: 'Settings Custom Roles',
          label: t('SIDEBAR.CUSTOM_ROLES'),
          icon: 'i-lucide-shield-plus',
          to: accountScopedRoute('custom_roles_list'),
        },
        {
          name: 'Settings Sla',
          label: t('SIDEBAR.SLA'),
          icon: 'i-lucide-clock-alert',
          to: accountScopedRoute('sla_list'),
        },
        {
          name: 'Conversation Workflow',
          label: t('SIDEBAR.CONVERSATION_WORKFLOW'),
          icon: 'i-lucide-workflow',
          to: accountScopedRoute('conversation_workflow_index'),
        },
        {
          name: 'Settings Security',
          label: t('SIDEBAR.SECURITY'),
          icon: 'i-lucide-shield',
          to: accountScopedRoute('security_settings_index'),
        },
        {
          name: 'Settings Subscription',
          label: t('SIDEBAR.SUBSCRIPTION'),
          icon: 'i-lucide-receipt',
          to: accountScopedRoute('subscription_settings_index'),
        },
        {
          name: 'Settings Billing',
          label: t('SIDEBAR.BILLING'),
          icon: 'i-lucide-credit-card',
          to: accountScopedRoute('billing_settings_index'),
        },
      ],
    },
  ];

  if (dashboardApps.value.length > 0) {
    const settingsIndex = items.findIndex(item => item.name === 'Settings');
    items.splice(settingsIndex, 0, {
      name: 'Apps',
      label: t('SIDEBAR.APPS'),
      icon: 'i-lucide-layout-grid',
      children: dashboardApps.value.map(app => ({
        name: `app-${app.id}`,
        label: app.title,
        to: accountScopedRoute('dashboard_app_view', { appId: app.id }),
        activeOn: ['dashboard_app_view'],
      })),
    });
  }

  return items;
});

const resolvePath = to => router.resolve(to)?.path || '/';

// The theme of the current route, which the rail highlights and whose items
// the panel lists. The URL is the source of truth, like in the Dashboard.
const activeGroup = computed(() =>
  menuItems.value.find(item => isMenuItemActive(item, route, resolvePath))
);

const isPanelVisible = computed(
  () =>
    !!activeGroup.value?.children?.length &&
    (isMobile.value || isPanelOpen.value)
);

// Settings sits at the foot of the rail, like in the Dashboard.
const FOOTER_GROUPS = ['Settings'];
const railItems = computed(() =>
  menuItems.value.filter(item => !FOOTER_GROUPS.includes(item.name))
);
const footerItems = computed(() =>
  menuItems.value.filter(item => FOOTER_GROUPS.includes(item.name))
);

// Rail sections, split by a line: overview | service | patients | growth.
const RAIL_SECTIONS = {
  Home: 'overview',
  VirtualClinic: 'overview',
  Inbox: 'service',
  Conversation: 'service',
  InternalChat: 'service',
  Tickets: 'service',
  Management: 'patients',
  Funnel: 'patients',
  Contacts: 'patients',
  Companies: 'patients',
};
const startsRailSection = index =>
  index > 0 &&
  (RAIL_SECTIONS[railItems.value[index].name] ?? 'growth') !==
    (RAIL_SECTIONS[railItems.value[index - 1].name] ?? 'growth');

provideSidebarContext({
  activeGroupName: computed(() => activeGroup.value?.name),
  isPanelVisible,
  isRailExpanded: showRailLabels,
  sidebarWidth: railWidth,
  setPanelOpen,
  togglePanel,
});

// On mobile, following a link closes the drawer; opening a theme keeps it.
const onNavClick = event => {
  if (event.target.closest('a')) closeMobileSidebar();
};
</script>

<template>
  <div
    v-if="isMobileSidebarOpen"
    class="fixed inset-0 z-[39] bg-[rgba(15,23,42,0.4)] md:hidden"
    @click="closeMobileSidebar"
  />
  <aside
    class="fixed inset-y-0 z-40 flex h-full text-sm ltr:left-0 rtl:right-0 md:relative md:z-auto md:ltr:translate-x-0 md:rtl:translate-x-0 md:shadow-none transition-transform duration-200 ease-out"
    :class="
      isMobileSidebarOpen
        ? 'translate-x-0 shadow-[0_10px_40px_-10px_rgba(0,0,0,0.35)]'
        : 'ltr:-translate-x-full rtl:translate-x-full'
    "
    @click="onNavClick"
  >
    <!-- Fold 1: icon rail -->
    <div
      class="flex h-full flex-shrink-0 flex-col gap-[3px] overflow-hidden bg-n-c1 py-3.5 ltr:pl-2.5 rtl:pr-2.5 transition-[width] duration-200 ease-[cubic-bezier(0.4,0,0.2,1)]"
      :class="showRailLabels ? 'w-[216px]' : 'w-[66px]'"
      @dblclick="onRailDoubleClick"
    >
      <div
        class="group/logo flex items-center pb-3.5 pt-1 w-[calc(100%-10px)]"
        :class="showRailLabels ? 'justify-between px-1.5' : 'justify-center'"
      >
        <router-link
          :to="accountScopedRoute('home_overview')"
          class="grid place-content-center size-10 rounded-nav"
          :title="t('SIDEBAR.HOME_OVERVIEW')"
          :aria-label="t('SIDEBAR.HOME_OVERVIEW')"
        >
          <Logo class="size-8" />
        </router-link>
        <button
          v-if="!isMobile"
          type="button"
          class="flex p-1 text-n-slate-11 transition-opacity focus-visible:opacity-100 hover:!opacity-100"
          :class="
            showRailLabels
              ? 'opacity-0 group-hover/logo:opacity-50'
              : 'sr-only focus-visible:not-sr-only'
          "
          :title="t(showRailLabels ? 'SIDEBAR.COLLAPSE' : 'SIDEBAR.EXPAND')"
          :aria-label="
            t(showRailLabels ? 'SIDEBAR.COLLAPSE' : 'SIDEBAR.EXPAND')
          "
          @click="toggleRail"
        >
          <span class="i-lucide-chevron-left rtl:rotate-180 size-4" />
        </button>
      </div>
      <nav
        class="flex flex-col flex-1 min-h-0 gap-[3px] overflow-y-auto overflow-x-hidden no-scrollbar"
      >
        <template v-if="!isProfessionalLogin">
          <router-link
            :to="{ name: 'search' }"
            class="flex items-center gap-3 rounded-[14px] py-2.5 text-[14.5px] font-medium text-n-c1-icon w-[calc(100%-10px)] hover:bg-n-c1-hover focus-visible:outline focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-n-ring"
            :class="showRailLabels ? 'px-3' : 'justify-center'"
            :title="`${t('COMBOBOX.SEARCH_PLACEHOLDER')} · ${searchShortcut}`"
            :aria-label="t('COMBOBOX.SEARCH_PLACEHOLDER')"
          >
            <span
              class="i-lucide-search size-[19px] flex-shrink-0 opacity-85"
            />
            <span v-if="showRailLabels" class="truncate">
              {{ t('COMBOBOX.SEARCH_PLACEHOLDER') }}
            </span>
          </router-link>
          <ComposeConversation align="start">
            <template #trigger="{ isOpen }">
              <button
                type="button"
                class="flex items-center gap-3 rounded-[14px] py-2.5 text-[14.5px] font-medium text-n-c1-icon w-[calc(100%-10px)] hover:bg-n-c1-hover focus-visible:outline focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-n-ring"
                :class="[
                  showRailLabels ? 'px-3' : 'justify-center',
                  { 'bg-n-c1-hover': isOpen },
                ]"
                :title="t('SIDEBAR.NEW_CONVERSATION')"
                :aria-label="t('SIDEBAR.NEW_CONVERSATION')"
              >
                <span
                  class="i-lucide-pen-line size-[19px] flex-shrink-0 opacity-85"
                />
                <span v-if="showRailLabels" class="truncate">
                  {{ t('SIDEBAR.NEW_CONVERSATION') }}
                </span>
              </button>
            </template>
          </ComposeConversation>
          <div class="h-px bg-n-weak mx-1.5 my-2 w-[calc(100%-22px)]" />
        </template>
        <ul class="flex flex-col gap-[3px] m-0 list-none min-w-0">
          <template v-for="(item, index) in railItems" :key="item.name">
            <li
              v-if="startsRailSection(index)"
              class="h-px bg-n-weak mx-1.5 my-2 w-[calc(100%-22px)] list-none"
              aria-hidden="true"
            />
            <SidebarGroup v-bind="item" />
          </template>
        </ul>
      </nav>
      <div class="flex flex-col gap-0.5 pt-1.5">
        <div class="h-px bg-n-weak mx-1.5 mb-2 w-[calc(100%-22px)]" />
        <ul class="flex flex-col gap-0.5 m-0 list-none min-w-0">
          <SidebarGroup
            v-for="item in footerItems"
            :key="item.name"
            v-bind="item"
            in-footer
          />
        </ul>
        <SidebarChangelogButton
          v-if="isOnChatwootCloud && !isACustomBrandedInstance"
        />
      </div>
    </div>
    <!-- Fold 2: items of the theme picked on the rail -->
    <SidebarPanel
      v-if="isPanelVisible"
      :name="activeGroup.name"
      :label="activeGroup.label"
      :children="activeGroup.children"
    >
      <SidebarChangelogCard
        v-if="isOnChatwootCloud && !isACustomBrandedInstance"
      />
    </SidebarPanel>
  </aside>
</template>
