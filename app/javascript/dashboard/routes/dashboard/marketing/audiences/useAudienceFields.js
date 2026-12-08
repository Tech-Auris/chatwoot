import { computed, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import format from 'date-fns/format';
import formatDistanceToNow from 'date-fns/formatDistanceToNow';
import fromUnixTime from 'date-fns/fromUnixTime';
import { resolveDateFnsLocale } from 'dashboard/helper/dateFnsLocale';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { ORIGEM_OPTIONS } from 'dashboard/helper/origemOptions';

// The fields an audience rule accepts (the same ones Audiences::Resolver
// supports), their choices and how a saved condition reads in the panel.
// A condition is the conversation filter's payload:
// { attribute_key, filter_operator, values: [value], query_operator }.
export const FIELD_KEYS = [
  'labels',
  'funnel_stage_id',
  'pipeline_stage_id',
  'loss_reason_id',
  'origem',
  'inbox_id',
  'assignee_id',
  'status',
  'last_activity_days_gt',
  'patient_birthday',
];

// "Sem atividade há mais de X dias": the conversation's last activity.
const INACTIVITY_DAYS = [3, 7, 14, 30, 60, 90];

const STATUSES = ['open', 'resolved', 'pending', 'snoozed'];

export function useAudienceFields() {
  const { t, locale } = useI18n();
  const store = useStore();
  // The patient's birthday is personal data: hidden from whoever cannot see
  // it, as the birthday filter on Pacientes.
  const canViewPii = usePolicy().checkFeatureAccess('contacts.view_pii');

  const labels = useMapGetter('labels/getLabels');
  const stages = useMapGetter('funnelStages/getFunnelStages');
  const lossReasons = useMapGetter('lossReasons/getLossReasons');
  const pipelines = useMapGetter('pipelines/getPipelines');
  const inboxes = useMapGetter('inboxes/getInboxes');
  const agents = useMapGetter('agents/getAgents');

  onMounted(() => {
    store.dispatch('labels/get');
    store.dispatch('funnelStages/get');
    store.dispatch('pipelines/get');
    store.dispatch('lossReasons/get');
    store.dispatch('inboxes/get');
    store.dispatch('agents/get');
  });

  const fieldLabels = computed(() => ({
    labels: t('AUDIENCES.FIELDS.LABELS'),
    funnel_stage_id: t('AUDIENCES.FIELDS.FUNNEL_STAGE_ID'),
    pipeline_stage_id: t('AUDIENCES.FIELDS.PIPELINE_STAGE_ID'),
    loss_reason_id: t('AUDIENCES.FIELDS.LOSS_REASON_ID'),
    origem: t('AUDIENCES.FIELDS.ORIGEM'),
    inbox_id: t('AUDIENCES.FIELDS.INBOX_ID'),
    assignee_id: t('AUDIENCES.FIELDS.ASSIGNEE_ID'),
    status: t('AUDIENCES.FIELDS.STATUS'),
    last_activity_days_gt: t('AUDIENCES.FIELDS.LAST_ACTIVITY_DAYS_GT'),
    patient_birthday: t('AUDIENCES.FIELDS.PATIENT_BIRTHDAY'),
  }));
  const fieldLabel = key => fieldLabels.value[key] || key;

  const statusLabels = computed(() => ({
    open: t('AUDIENCES.STATUS.OPEN'),
    resolved: t('AUDIENCES.STATUS.RESOLVED'),
    pending: t('AUDIENCES.STATUS.PENDING'),
    snoozed: t('AUDIENCES.STATUS.SNOOZED'),
  }));

  const fields = computed(() =>
    FIELD_KEYS.filter(key => key !== 'patient_birthday' || canViewPii).map(
      key => ({ value: key, label: fieldLabel(key) })
    )
  );

  const optionsFor = key => {
    switch (key) {
      case 'labels':
        return (labels.value || []).map(l => ({
          value: l.title,
          label: l.title,
        }));
      case 'funnel_stage_id':
        return (stages.value || []).map(s => ({ value: s.id, label: s.name }));
      case 'pipeline_stage_id':
        return (pipelines.value || []).flatMap(pipeline =>
          pipeline.stages.map(stage => ({
            value: stage.id,
            label: `${pipeline.name} · ${stage.name}`,
          }))
        );
      case 'loss_reason_id':
        return (lossReasons.value || []).map(r => ({
          value: r.id,
          label: r.name,
        }));
      case 'origem':
        return ORIGEM_OPTIONS.map(o => ({ value: o, label: o }));
      case 'inbox_id':
        return (inboxes.value || []).map(i => ({ value: i.id, label: i.name }));
      case 'assignee_id':
        return (agents.value || []).map(a => ({ value: a.id, label: a.name }));
      case 'status':
        return STATUSES.map(s => ({ value: s, label: statusLabels.value[s] }));
      case 'last_activity_days_gt':
        return INACTIVITY_DAYS.map(days => ({
          value: days,
          label: t('AUDIENCES.INACTIVITY_DAYS', { days }),
        }));
      case 'patient_birthday':
        return [{ value: 'today', label: t('AUDIENCES.BIRTHDAY.TODAY') }];
      default:
        return [];
    }
  };

  // Labels read "inclui / não inclui"; inactivity "há mais de"; every other
  // field "é / não é".
  const operatorsFor = key => {
    if (key === 'last_activity_days_gt') {
      return [{ value: 'equal_to', label: t('AUDIENCES.OPERATORS.MORE_THAN') }];
    }
    if (key === 'patient_birthday') {
      return [{ value: 'equal_to', label: t('AUDIENCES.OPERATORS.IS') }];
    }
    return key === 'labels'
      ? [
          { value: 'equal_to', label: t('AUDIENCES.OPERATORS.INCLUDES') },
          { value: 'not_equal_to', label: t('AUDIENCES.OPERATORS.EXCLUDES') },
        ]
      : [
          { value: 'equal_to', label: t('AUDIENCES.OPERATORS.IS') },
          { value: 'not_equal_to', label: t('AUDIENCES.OPERATORS.IS_NOT') },
        ];
  };

  const describe = condition => {
    const key = condition.attribute_key;
    const operator = operatorsFor(key).find(
      o => o.value === condition.filter_operator
    );
    const value = (condition.values || []).map(v => {
      const option = optionsFor(key).find(o => String(o.value) === String(v));
      return option ? option.label : v;
    });
    return `${fieldLabel(key)} ${operator?.label || ''} ${value.join(', ')}`;
  };

  const formatDate = value => format(new Date(`${value}T00:00:00`), 'dd/MM');

  const describeWindow = (window = {}) => {
    if (window.type === 'last_days') {
      return t('AUDIENCES.WINDOW.LAST_DAYS', { days: window.days });
    }
    if (window.type === 'range') {
      // Still being filled in: no dates to show yet.
      if (!window.from || !window.to) return t('AUDIENCES.FORM.WINDOW_RANGE');
      return t('AUDIENCES.WINDOW.RANGE', {
        from: formatDate(window.from),
        to: formatDate(window.to),
      });
    }
    return t('AUDIENCES.WINDOW.ALL');
  };

  const labelColor = title =>
    (labels.value || []).find(label => label.title === title)?.color;

  // "há 2 minutos", in the account's language.
  const timeAgo = timestamp =>
    formatDistanceToNow(fromUnixTime(timestamp), {
      addSuffix: true,
      locale: resolveDateFnsLocale(locale.value),
    });

  return {
    fields,
    optionsFor,
    operatorsFor,
    describe,
    describeWindow,
    labelColor,
    timeAgo,
  };
}
