// What the clinic overview and the "Cadastro essencial" pill need to show the readiness
// computed by the server (Clinic::Readiness): colors, groups, texts and where each item leads.

// Bar and number color: locked or under 50 red, under 80 yellow, else green (`band` from the server).
export const BAND_CLASSES = {
  red: {
    text: 'text-n-ruby-11',
    bar: '[&::-webkit-progress-value]:bg-n-ruby-9 [&::-moz-progress-bar]:bg-n-ruby-9',
  },
  yellow: {
    text: 'text-n-amber-11',
    bar: '[&::-webkit-progress-value]:bg-n-amber-9 [&::-moz-progress-bar]:bg-n-amber-9',
  },
  green: {
    text: 'text-n-teal-11',
    bar: '[&::-webkit-progress-value]:bg-n-teal-9 [&::-moz-progress-bar]:bg-n-teal-9',
  },
  neutral: {
    text: 'text-n-slate-11',
    bar: '[&::-webkit-progress-value]:bg-n-slate-8 [&::-moz-progress-bar]:bg-n-slate-8',
  },
};

// Checklist groups, in order: essential ("sem isto a Auris não atende"), operational ("Para
// resolver") and enrichment ("Para responder melhor").
export const LAYERS = ['essential', 'operational', 'enrichment'];

// Items without a guided setup block (identity, zip_code) and the per-unit rows open the
// Configurações › Clínica tab of the subject.
export const ITEM_TABS = {
  identity: 'ASSISTANT',
  units: 'INFO',
  contact: 'INFO',
  zip_code: 'INFO',
  business_hours: 'HOURS',
  specific_rules: 'POLICIES',
  private_care: 'INSURANCE',
  procedures: 'PROCEDURES',
  professionals: 'PROFESSIONALS',
  schedules: 'PROFESSIONALS',
  links: 'PROFESSIONALS',
};

export const settingsRouteFor = (accountId, itemKey, unitId) => ({
  name: 'clinic_settings_index',
  params: { accountId },
  query: {
    tab: ITEM_TABS[itemKey] || 'INFO',
    ...(unitId ? { unit: unitId } : {}),
  },
});

// The guided setup block an item opens (`block` from Clinic::Readiness::Scope; null = none).
export const blockFor = (items, itemKey) =>
  items.find(item => item.key === itemKey)?.block || null;

// The overview's "Cadastro guiado" button: while the readiness is under 100 and the manager has
// not finished the guided setup. The checklist items keep opening it afterwards.
export const showGuidedSetupButton = readiness =>
  !!readiness && readiness.score < 100 && !readiness.onboarding_completed;

export const groupItems = items =>
  LAYERS.map(layer => ({
    layer,
    pending: items.filter(item => item.layer === layer && !item.done),
  })).filter(group => group.pending.length);

const IDENTITY_PROBLEM_KEYS = {
  blank: problem => `BLANK_${problem.field.toUpperCase()}`,
  long: () => 'LONG_ROLE',
  goal: () => 'GOAL_SCOPE',
};

// The line under an item that is not done ("8 procedimento(s) sem duração ou preço").
export const pendingText = (item, t) => {
  const base = `CLINIC_OVERVIEW.ITEMS.${item.key.toUpperCase()}`;
  const detail = item.detail || {};
  switch (item.key) {
    case 'identity': {
      const [first] = detail.problems || [];
      if (!first) return '';
      const problem = t(
        `CLINIC_OVERVIEW.IDENTITY_PROBLEMS.${IDENTITY_PROBLEM_KEYS[first.code](first)}`,
        { length: first.length }
      );
      return t(`${base}.PENDING`, {
        count: detail.problems.length,
        problem,
      });
    }
    case 'procedures':
    case 'professionals':
      if (!detail.total) return t(`${base}.NONE`);
      return t(
        detail.requires_duration
          ? `${base}.PENDING_DURATION`
          : `${base}.PENDING`,
        { count: detail.missing }
      );
    case 'schedules':
      return t(`${base}.PENDING`, { count: detail.missing });
    case 'links':
      return [
        detail.procedures_missing &&
          t(`${base}.PROCEDURES`, { count: detail.procedures_missing }),
        detail.insurers_missing &&
          t(`${base}.INSURERS`, { count: detail.insurers_missing }),
      ]
        .filter(Boolean)
        .join(' · ');
    default:
      return t(`${base}.PENDING`);
  }
};

const MINUTE = 60;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;

// "agora há pouco", "há 5 min", "há 2 h", "ontem", "há 3 dias" (the Dashboard's wording).
export const timeAgo = (timestamp, t, now = Date.now() / 1000) => {
  const seconds = Math.max(0, now - timestamp);
  if (seconds < 5 * MINUTE) return t('CLINIC_OVERVIEW.TIME_AGO.NOW');
  if (seconds < HOUR)
    return t('CLINIC_OVERVIEW.TIME_AGO.MINUTES', {
      count: Math.floor(seconds / MINUTE),
    });
  if (seconds < DAY)
    return t('CLINIC_OVERVIEW.TIME_AGO.HOURS', {
      count: Math.floor(seconds / HOUR),
    });
  if (seconds < 2 * DAY) return t('CLINIC_OVERVIEW.TIME_AGO.YESTERDAY');
  return t('CLINIC_OVERVIEW.TIME_AGO.DAYS', {
    count: Math.floor(seconds / DAY),
  });
};
