import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import languages from 'dashboard/components/widgets/conversation/advancedFilterItems/languages';
import countries from 'shared/constants/countries';
import { useStoreGetters, useMapGetter } from 'dashboard/composables/store';

import {
  funnelStageDot,
  getActionOptions,
  getConditionOptions,
} from 'dashboard/helper/automationHelper';
import {
  MESSAGE_CONDITION_VALUES,
  PRIORITY_CONDITION_VALUES,
  SENDER_TYPE_CONDITION_VALUES,
} from 'dashboard/constants/automation';
import { ORIGEM_OPTIONS } from 'dashboard/helper/origemOptions';

/**
 * This is a shared composables that holds utilities used to build dropdown and file options
 * @returns {Object} An object containing various automation-related functions and computed properties.
 */
export default function useAutomationValues() {
  const getters = useStoreGetters();
  const { t } = useI18n();
  const agents = useMapGetter('agents/getVerifiedNonInternalAgents');
  const campaigns = useMapGetter('campaigns/getAllCampaigns');
  const contacts = useMapGetter('contacts/getContacts');
  const inboxes = useMapGetter('inboxes/getInboxes');
  const labels = useMapGetter('labels/getLabels');
  const teams = useMapGetter('teams/getTeams');
  const funnelStages = useMapGetter('funnelStages/getFunnelStages');
  const pipelines = useMapGetter('pipelines/getPipelines');
  // Every stage of every clinic pipeline, for rules saved with
  // `pipeline_stage_id` / `move_to_pipeline_stage`. Perdido asks for the
  // loss reason like the Agendamento's.
  const pipelineStageOptions = computed(() =>
    (pipelines.value || []).flatMap(pipeline =>
      pipeline.stages.map(stage => ({
        id: stage.id,
        name: stage.name,
        color: stage.color,
        icon: funnelStageDot(stage.color),
        pipelineId: pipeline.id,
        requires_loss_reason: stage.kind === 'lost',
      }))
    )
  );
  const lossReasons = useMapGetter('lossReasons/getLossReasons');
  const slaPolicies = useMapGetter('sla/getSLA');
  // Only the conversation's own attributes: the action clears keys on the conversation.
  const conversationCustomAttributes = computed(() =>
    (getters['attributes/getAttributes'].value || []).filter(
      attribute => attribute.attribute_model === 'conversation_attribute'
    )
  );

  const booleanFilterOptions = computed(() => [
    { id: true, name: t('FILTER.ATTRIBUTE_LABELS.TRUE') },
    { id: false, name: t('FILTER.ATTRIBUTE_LABELS.FALSE') },
  ]);

  const statusFilterItems = computed(() => {
    return {
      open: {
        TEXT: t('CHAT_LIST.CHAT_STATUS_FILTER_ITEMS.open.TEXT'),
      },
      resolved: {
        TEXT: t('CHAT_LIST.CHAT_STATUS_FILTER_ITEMS.resolved.TEXT'),
      },
      pending: {
        TEXT: t('CHAT_LIST.CHAT_STATUS_FILTER_ITEMS.pending.TEXT'),
      },
      snoozed: {
        TEXT: t('CHAT_LIST.CHAT_STATUS_FILTER_ITEMS.snoozed.TEXT'),
      },
      all: {
        TEXT: t('CHAT_LIST.CHAT_STATUS_FILTER_ITEMS.all.TEXT'),
      },
    };
  });

  const statusFilterOptions = computed(() => {
    const statusFilters = statusFilterItems.value;
    return Object.keys(statusFilters).map(status => ({
      id: status,
      name: statusFilters[status].TEXT,
    }));
  });

  const messageTypeOptions = computed(() =>
    MESSAGE_CONDITION_VALUES.map(item => ({
      id: item.id,
      name: t(`AUTOMATION.MESSAGE_TYPES.${item.i18nKey}`),
    }))
  );

  const senderTypeOptions = computed(() =>
    SENDER_TYPE_CONDITION_VALUES.map(item => ({
      id: item.id,
      name: t(`AUTOMATION.SENDER_TYPES.${item.i18nKey}`),
    }))
  );

  // "Em fluxo": the API keeps the answer as the strings 'true' / 'false'.
  const flowActiveOptions = computed(() => [
    { id: 'true', name: t('AUTOMATION.FLOW_ACTIVE_TYPES.YES') },
    { id: 'false', name: t('AUTOMATION.FLOW_ACTIVE_TYPES.NO') },
  ]);

  // "Iniciar fluxo" starts only flows that run: active or in testing.
  const activeFlows = useMapGetter('flows/getActiveFlows');
  const flowOptions = computed(() =>
    (activeFlows.value || []).map(({ id, name }) => ({ id, name }))
  );

  const aiStatusOptions = computed(() => [
    { id: true, name: t('AUTOMATION.AI_STATUS_TYPES.ENABLED') },
    { id: false, name: t('AUTOMATION.AI_STATUS_TYPES.DISABLED') },
  ]);

  const priorityOptions = computed(() =>
    PRIORITY_CONDITION_VALUES.map(item => ({
      id: item.id,
      name: t(`AUTOMATION.PRIORITY_TYPES.${item.i18nKey}`),
    }))
  );

  // Fixed vocabulary from ORIGEM_OPTIONS — same list rendered in the sidebar
  // dropdown and the funnel filters. Fed into both the condition (multi-select
  // filter over `conversations.origem`) and the action (assign_origem writes
  // the same column on the conversation).
  const origemOptions = computed(() =>
    ORIGEM_OPTIONS.map(name => ({ id: name, name }))
  );

  // Conversion events configured in Settings → Marketing Analytics. Only the
  // ones flagged as `automation_action` triggers show here — funnel-stage /
  // label events fire on their own path and picking them here would double-
  // dispatch on the same conversation.
  const conversionEvents = useMapGetter('conversionEvents/getConversionEvents');
  const conversionEventOptions = computed(() =>
    (conversionEvents.value || [])
      .filter(ev => ev.trigger_type === 'automation_action' && ev.enabled)
      .map(ev => ({ id: ev.id, name: ev.name }))
  );

  // Stages a rule can move a conversation to. A stage that demands a loss
  // reason (Perdido) carries the flag, so the action asks for the reason too.
  const funnelStageOptions = computed(() =>
    (funnelStages.value || []).map(stage => ({
      id: stage.id,
      name: stage.name,
      icon: funnelStageDot(stage.color),
      requires_loss_reason: stage.requires_loss_reason,
    }))
  );

  /**
   * Adds a translated "None" option to the beginning of a list
   * @param {Array} list - The list to add "None" to
   * @returns {Array} A new array with "None" option at the beginning
   */
  const addNoneToList = list => [
    {
      id: 'nil',
      name: t('AUTOMATION.NONE_OPTION') || 'None',
    },
    ...(list || []),
  ];

  /**
   * Gets the condition dropdown values for a given type.
   * @param {string} type - The type of condition.
   * @returns {Array} An array of condition dropdown values.
   */
  const getConditionDropdownValues = type => {
    return getConditionOptions({
      agents: agents.value,
      aiStatusOptions: aiStatusOptions.value,
      booleanFilterOptions: booleanFilterOptions.value,
      campaigns: campaigns.value,
      contacts: contacts.value,
      customAttributes: getters['attributes/getAttributes'].value,
      inboxes: inboxes.value,
      labels: labels.value,
      statusFilterOptions: statusFilterOptions.value,
      priorityOptions: priorityOptions.value,
      messageTypeOptions: messageTypeOptions.value,
      senderTypeOptions: senderTypeOptions.value,
      teams: teams.value,
      funnelStages: funnelStages.value,
      pipelineStages: pipelineStageOptions.value,
      lossReasons: lossReasons.value,
      languages,
      countries,
      origemOptions: origemOptions.value,
      flowActiveOptions: flowActiveOptions.value,
      type,
    });
  };

  /**
   * Gets the action dropdown values for a given type.
   * @param {string} type - The type of action.
   * @returns {Array} An array of action dropdown values.
   */
  const getActionDropdownValues = type => {
    let agentsList = agents.value;
    if (type === 'assign_agent') {
      agentsList = [
        {
          id: 'last_responding_agent',
          name: t('AUTOMATION.LAST_RESPONDING_AGENT'),
        },
        ...agentsList,
      ];
    }

    return getActionOptions({
      agents: agentsList,
      labels: labels.value,
      teams: teams.value,
      slaPolicies: slaPolicies.value,
      conversationCustomAttributes: conversationCustomAttributes.value,
      languages,
      type,
      addNoneToListFn: addNoneToList,
      priorityOptions: priorityOptions.value,
      origemOptions: origemOptions.value,
      conversionEventOptions: conversionEventOptions.value,
      funnelStageOptions: funnelStageOptions.value,
      pipelineStageOptions: pipelineStageOptions.value,
      flowOptions: flowOptions.value,
    });
  };

  return {
    aiStatusOptions,
    booleanFilterOptions,
    statusFilterItems,
    statusFilterOptions,
    priorityOptions,
    messageTypeOptions,
    senderTypeOptions,
    getConditionDropdownValues,
    getActionDropdownValues,
    agents,
    campaigns,
    contacts,
    inboxes,
    labels,
    teams,
    slaPolicies,
  };
}
