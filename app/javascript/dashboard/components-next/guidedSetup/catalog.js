// The guided setup's blocks 3–5 (Convênios, Procedimentos, Profissionais), ported from the
// Dashboard's CadastroInicial (tipos.ts + persistencia.ts): the drafts the wizard edits, the API
// (Clinic::GuidedSetup) ⇄ draft mapping and the rules of each modal. The wizard works by name across
// the units, like the Dashboard; inside the browser each item has a local `key` so a rename keeps
// the procedures and professionals pointing at it. Unit tested in specs/catalog.spec.js.

export const DEFAULT_TABLE = 'Particular';
// "Sem prefixo" + the Dashboard's list (Professional::PREFIXES).
export const PROFESSIONAL_PREFIXES = [
  '',
  'dr',
  'dra',
  'enfa',
  'enf',
  'fisio',
  'fono',
  'nutr',
  'psic',
  'prof',
];
export const MAX_SPECIALTIES = 5;
export const TABLE_NAME_MAX = 100;
export const INSURER_NAME_MAX = 100;
export const INSURER_NOTE_MAX = 100;
export const PROCEDURE_NAME_MAX = 150;
export const PROCEDURE_NOTE_MAX = 200;
export const CATEGORY_NAME_MAX = 100;
export const ALL_PLANS = '*';

let sequence = 0;
export const newKey = prefix => {
  sequence += 1;
  return `${prefix}-${sequence}`;
};

export const normalize = value =>
  String(value ?? '')
    .trim()
    .toLowerCase();
export const sameName = (a, b) => normalize(a) === normalize(b);
// "Particular" has its own flow: it is never an extra table nor an insurer.
export const isReservedName = name => sameName(name, DEFAULT_TABLE);
const isDuplicate = (name, others) =>
  !!name.trim() && others.some(other => sameName(other, name));

export const toggle = (list, value) =>
  list.includes(value) ? list.filter(item => item !== value) : [...list, value];

export const planId = (insurerKey, plan) =>
  `${insurerKey}::${plan ?? ALL_PLANS}`;
const splitPlanId = id => {
  const [insurerKey, ...rest] = id.split('::');
  const plan = rest.join('::');
  return { insurerKey, plan: plan === ALL_PLANS ? null : plan };
};

export const emptyCatalog = () => ({
  privateOnly: false,
  tables: [],
  insurers: [],
  kinds: [],
  procedures: [],
  specialties: [],
  professionals: [],
});

/* ── Drafts ──────────────────────────────────────────────────────────── */

export const emptyTable = (unitIds = []) => ({
  key: newKey('tb'),
  name: '',
  savedName: '',
  unit_ids: [...unitIds],
});

export const emptyInsurer = (unitIds = []) => ({
  key: newKey('cv'),
  name: '',
  savedName: '',
  all_plans: false,
  all_procedures: false,
  plans: [],
  notes: '',
  unit_ids: [...unitIds],
});

// "Agendado pela Auris" and "Requer profissional específico" start on, like the Dashboard.
// A procedure imported "sem valor" stays unset until someone types a price or marks it on request.
const procedurePriceState = procedure => {
  if (procedure.on_request) return 'on_request';
  return procedure.price_cents > 0 ? 'amount' : 'unset';
};

export const emptyProcedure = (category = null, unitIds = []) => ({
  key: newKey('pr'),
  name: '',
  savedName: '',
  category: category ? { ...category } : { kind_id: null, name: '' },
  isNewCategory: !!category && !category.kind_id && !!category.name,
  unit_ids: [...unitIds],
  notes: '',
  duration_minutes: null,
  ai_bookable: true,
  requires_professional: true,
  on_request: false,
  price_cents: 0,
  // { [tableKey]: { amount_cents, on_request, inactive } }; no entry = follows the private price.
  table_prices: {},
  // planId()s, only without a specific professional.
  coverages: [],
});

export const emptyProfessional = (unitIds = []) => ({
  key: newKey('pf'),
  id: null,
  prefix: '',
  name: '',
  specialties: [],
  unit_ids: [...unitIds],
  // insurer keys
  insurers: [],
  // [{ procedure: key, tables_off: [table keys], plans: [planId] }]
  procedures: [],
});

export const clone = value => JSON.parse(JSON.stringify(value));

// GET clinic_setup/catalog → the drafts.
export const toCatalogDraft = (payload = {}) => {
  const tables = (payload.price_tables || []).map(table => ({
    key: newKey('tb'),
    name: table.name,
    savedName: table.name,
    unit_ids: [...table.unit_ids],
  }));
  const insurers = (payload.insurers || []).map(insurer => ({
    key: newKey('cv'),
    name: insurer.name,
    savedName: insurer.name,
    all_plans: !!insurer.all_plans,
    all_procedures: !!insurer.all_procedures,
    plans: [...(insurer.plans || [])],
    notes: insurer.notes || '',
    unit_ids: [...insurer.unit_ids],
  }));
  const tableKey = name =>
    tables.find(table => sameName(table.name, name))?.key;
  const insurerKey = name =>
    insurers.find(insurer => sameName(insurer.name, name))?.key;
  const toPlanId = ({ insurer, plan }) => {
    const key = insurerKey(insurer);
    return key ? planId(key, plan) : null;
  };

  const procedures = (payload.procedures || []).map(procedure => {
    const tablePrices = {};
    (procedure.table_prices || []).forEach(rule => {
      const key = tableKey(rule.table);
      if (!key) return;
      tablePrices[key] = {
        amount_cents: rule.price_state === 'amount' ? rule.amount_cents : 0,
        on_request: rule.price_state === 'on_request' && rule.active,
        inactive: !rule.active,
      };
    });
    const category = procedure.category || { kind_id: null, name: '' };
    return {
      key: newKey('pr'),
      name: procedure.name,
      savedName: procedure.name,
      category: { kind_id: category.kind_id, name: category.name || '' },
      isNewCategory: !category.kind_id && !!category.name,
      unit_ids: [...procedure.unit_ids],
      notes: procedure.notes || '',
      duration_minutes: procedure.duration_minutes,
      ai_bookable: !!procedure.ai_bookable,
      requires_professional: !!procedure.requires_specific_professional,
      on_request: procedure.price_state === 'on_request',
      price_cents: procedure.base_price_cents || 0,
      table_prices: tablePrices,
      coverages: (procedure.coverages || []).map(toPlanId).filter(Boolean),
    };
  });
  const procedureKey = name =>
    procedures.find(procedure => sameName(procedure.name, name))?.key;

  const professionals = (payload.professionals || []).map(professional => ({
    key: newKey('pf'),
    id: professional.id,
    prefix: professional.prefix || '',
    name: professional.name,
    specialties: [...professional.specialties],
    unit_ids: [...professional.unit_ids],
    insurers: professional.insurers.map(insurerKey).filter(Boolean),
    procedures: professional.procedures
      .map(link => ({
        procedure: procedureKey(link.name),
        tables_off: link.tables_off.map(tableKey).filter(Boolean),
        plans: link.plans.map(toPlanId).filter(Boolean),
      }))
      .filter(link => link.procedure),
  }));

  return {
    privateOnly: !!payload.private_only,
    tables,
    insurers,
    kinds: payload.category_kinds || [],
    procedures,
    specialties: payload.specialties || [],
    professionals,
  };
};

/* ── Drafts → API ────────────────────────────────────────────────────── */

const byKey = (list, key) => list.find(item => item.key === key);

// After a save is queued, the current name is what the server knows.
export const markSaved = list =>
  list.forEach(item => {
    item.savedName = item.name.trim();
  });

export const insurersPayload = ({ tables, insurers }) => ({
  price_tables: tables.map(table => ({
    name: table.name.trim(),
    original_name: table.savedName || null,
    unit_ids: table.unit_ids,
  })),
  insurers: insurers.map(insurer => ({
    name: insurer.name.trim(),
    original_name: insurer.savedName || null,
    all_plans: insurer.all_plans,
    all_procedures: insurer.all_procedures,
    plans: insurer.all_plans ? [] : insurer.plans,
    notes: insurer.notes.trim(),
    unit_ids: insurer.unit_ids,
  })),
});

const planPayload = (insurers, id) => {
  const { insurerKey, plan } = splitPlanId(id);
  const insurer = byKey(insurers, insurerKey);
  return insurer ? { insurer: insurer.name.trim(), plan } : null;
};

export const proceduresPayload = ({ procedures, tables, insurers }) => ({
  procedures: procedures.map(procedure => ({
    name: procedure.name.trim(),
    original_name: procedure.savedName || null,
    category: procedure.category.kind_id
      ? { kind_id: procedure.category.kind_id }
      : { name: procedure.category.name.trim() },
    unit_ids: procedure.unit_ids,
    notes: procedure.notes.trim(),
    duration_minutes: procedure.duration_minutes,
    ai_bookable: procedure.ai_bookable && !procedure.on_request,
    requires_specific_professional: procedure.requires_professional,
    price_state: procedurePriceState(procedure),
    base_price_cents:
      procedurePriceState(procedure) === 'amount'
        ? procedure.price_cents
        : null,
    table_prices: Object.entries(procedure.table_prices)
      .filter(([key]) => byKey(tables, key))
      .map(([key, rule]) => ({
        table: byKey(tables, key).name.trim(),
        price_state:
          !rule.on_request && rule.amount_cents > 0 ? 'amount' : 'on_request',
        amount_cents: rule.amount_cents > 0 ? rule.amount_cents : null,
        active: !rule.inactive,
      })),
    coverages: procedure.requires_professional
      ? []
      : procedure.coverages
          .map(id => planPayload(insurers, id))
          .filter(Boolean),
  })),
});

export const professionalPayload = (
  { procedures, tables, insurers },
  professional
) => ({
  id: professional.id,
  prefix: professional.prefix || null,
  name: professional.name.trim(),
  specialties: professional.specialties,
  unit_ids: professional.unit_ids,
  insurers: professional.insurers
    .map(key => byKey(insurers, key)?.name.trim())
    .filter(Boolean),
  procedures: professional.procedures
    .filter(link => byKey(procedures, link.procedure))
    .map(link => ({
      name: byKey(procedures, link.procedure).name.trim(),
      tables_off: link.tables_off
        .map(key => byKey(tables, key)?.name.trim())
        .filter(Boolean),
      plans: link.plans.map(id => planPayload(insurers, id)).filter(Boolean),
    })),
});

/* ── Rules ───────────────────────────────────────────────────────────── */

const otherNames = (list, draft) =>
  list.filter(item => item.key !== draft.key).map(item => item.name);

export const tableMissing = (draft, tables, t) => {
  const base = 'GUIDED_SETUP.PRICE_TABLES.MISSING';
  if (!draft.name.trim()) return t(`${base}.NAME`);
  if (isReservedName(draft.name)) return t(`${base}.RESERVED`);
  if (isDuplicate(draft.name, otherNames(tables, draft)))
    return t(`${base}.DUPLICATE`);
  if (!draft.unit_ids.length) return t(`${base}.UNITS`);
  return '';
};

export const insurerMissing = (draft, insurers, t) => {
  const base = 'GUIDED_SETUP.INSURERS_STEP.MISSING';
  if (!draft.name.trim()) return t(`${base}.NAME`);
  if (isReservedName(draft.name)) return t(`${base}.RESERVED`);
  if (isDuplicate(draft.name, otherNames(insurers, draft)))
    return t(`${base}.DUPLICATE`);
  if (!draft.all_plans && !draft.plans.length) return t(`${base}.PLANS`);
  if (!draft.unit_ids.length) return t(`${base}.UNITS`);
  return '';
};

export const hasCategory = procedure =>
  !!procedure.category.kind_id || !!procedure.category.name.trim();

// Duration is required here (the readiness asks for it; the Dashboard does not).
export const isProcedureComplete = procedure =>
  Number(procedure.duration_minutes) > 0 &&
  (procedure.on_request || procedure.price_cents > 0);

export const procedureMissing = (draft, procedures, t) => {
  const base = 'GUIDED_SETUP.PROCEDURES_STEP.MISSING';
  if (!draft.name.trim()) return t(`${base}.NAME`);
  if (isDuplicate(draft.name, otherNames(procedures, draft)))
    return t(`${base}.DUPLICATE`);
  if (!hasCategory(draft)) return t(`${base}.CATEGORY`);
  if (!draft.unit_ids.length) return t(`${base}.UNITS`);
  if (!(Number(draft.duration_minutes) > 0)) return t(`${base}.DURATION`);
  if (!draft.on_request && !(draft.price_cents > 0)) return t(`${base}.PRICE`);
  return '';
};

export const isProfessionalComplete = professional =>
  !!professional.name.trim() &&
  professional.specialties.length > 0 &&
  professional.unit_ids.length > 0;

// "Falta o nome, a especialidade, as unidades" (only what is missing).
export const professionalMissing = (draft, t) => {
  const items = [
    !draft.name.trim() && 'NAME',
    !draft.specialties.length && 'SPECIALTY',
    !draft.unit_ids.length && 'UNITS',
  ].filter(Boolean);
  if (!items.length) return '';
  return t('GUIDED_SETUP.PROFESSIONALS_STEP.MISSING', {
    items: items
      .map(item => t(`GUIDED_SETUP.PROFESSIONALS_STEP.MISSING_ITEMS.${item}`))
      .join(', '),
  });
};

// Before leaving block 5: who has no procedure, or no insurer while the clinic takes insurers.
export const unlinkedProfessionals = ({ professionals, insurers }) =>
  professionals
    .map((professional, index) => ({
      index,
      professional,
      missing: [
        !professional.procedures.length && 'procedures',
        insurers.length > 0 && !professional.insurers.length && 'insurers',
      ].filter(Boolean),
    }))
    .filter(item => item.missing.length);

/* ── What each screen lists ──────────────────────────────────────────── */

const sharesUnit = (unitIds, others) => unitIds.some(id => others.includes(id));

// "Unimed · Premium" / "Unimed · todos os planos", for the insurers of the given units (and,
// optionally, only the given insurer keys).
export const planOptions = (insurers, t, { unitIds, insurerKeys } = {}) =>
  insurers
    .filter(insurer => !unitIds || sharesUnit(insurer.unit_ids, unitIds))
    .filter(insurer => !insurerKeys || insurerKeys.includes(insurer.key))
    .flatMap(insurer =>
      insurer.all_plans
        ? [
            {
              id: planId(insurer.key, null),
              label: t('GUIDED_SETUP.PLAN_ALL', { insurer: insurer.name }),
            },
          ]
        : insurer.plans.map(plan => ({
            id: planId(insurer.key, plan),
            label: `${insurer.name} · ${plan}`,
          }))
    );

// The extra tables offered in the units, minus the ones turned off in the procedure.
export const tablesOfProcedure = (tables, procedure, unitIds) =>
  tables.filter(
    table =>
      sharesUnit(table.unit_ids, unitIds || procedure.unit_ids) &&
      !procedure.table_prices[table.key]?.inactive
  );

// The procedures of the professional's units.
export const proceduresOfUnits = (procedures, unitIds) =>
  procedures.filter(procedure => sharesUnit(procedure.unit_ids, unitIds));

export const formatCents = cents =>
  (cents / 100).toLocaleString('pt-BR', {
    style: 'currency',
    currency: 'BRL',
  });

// "R$ 300,00" / "Sob consulta" / "Sem valor".
export const procedurePriceLabel = (procedure, t) => {
  if (procedure.on_request) return t('GUIDED_SETUP.PRICE.ON_REQUEST');
  return procedure.price_cents > 0
    ? formatCents(procedure.price_cents)
    : t('GUIDED_SETUP.PRICE.NONE');
};

// The price in one table: its own, on request, or the private one.
export const tablePriceLabel = (procedure, tableKey, t) => {
  const rule = procedure.table_prices[tableKey];
  if (rule?.on_request) return t('GUIDED_SETUP.PRICE.ON_REQUEST');
  if (rule?.amount_cents > 0) return formatCents(rule.amount_cents);
  return procedurePriceLabel(procedure, t);
};

// "Todas as unidades" when it is all of them (and more than one); else the names.
export const unitNames = (ids, units, t) =>
  ids.length === units.length && units.length > 1
    ? t('GUIDED_SETUP.ALL_UNITS')
    : ids
        .map(id => units.find(unit => unit.id === id)?.name)
        .filter(Boolean)
        .join(', ');

export const prefixLabel = (prefix, t) =>
  prefix ? t(`GUIDED_SETUP.PREFIXES.${prefix.toUpperCase()}`) : '';

export const professionalDisplayName = (professional, t) =>
  [prefixLabel(professional.prefix, t), professional.name.trim()]
    .filter(Boolean)
    .join(' ');

// The categories the procedures use (the "M categorias" of the review and the final screen).
export const categoryCount = procedures =>
  new Set(
    procedures.map(procedure =>
      procedure.category.kind_id
        ? `kind:${procedure.category.kind_id}`
        : `name:${normalize(procedure.category.name)}`
    )
  ).size;

export const categoryLabel = (procedure, kinds) =>
  procedure.category.kind_id
    ? kinds.find(kind => kind.id === procedure.category.kind_id)?.name || ''
    : procedure.category.name;

// The clinic's own categories already used in the wizard (the "Da clínica" group).
export const customCategories = procedures => {
  const names = procedures
    .filter(procedure => !procedure.category.kind_id)
    .map(procedure => procedure.category.name.trim())
    .filter(Boolean);
  return names.filter(
    (name, index) => names.findIndex(other => sameName(other, name)) === index
  );
};

// Puts the draft back in its list (by key), or adds it at the end.
export const upsertByKey = (list, item) => {
  const index = list.findIndex(other => other.key === item.key);
  if (index === -1) list.push(item);
  else list.splice(index, 1, item);
};
