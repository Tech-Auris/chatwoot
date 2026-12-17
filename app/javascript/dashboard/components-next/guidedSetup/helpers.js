import { isProcedureComplete, isProfessionalComplete } from './catalog';

// Pure rules of the guided setup ("Cadastro guiado"), ported from the Dashboard's CadastroInicial
// (tipos.ts + CadastroInicial.tsx): the block order, progress, which blocks are unlocked, the
// summary and the "what is missing" line of each block, the unit draft ⇄ API mapping and the
// business hours shortcuts. Everything here is unit tested (specs/helpers.spec.js).

// The five blocks, in order. The ids match `block` in Clinic::Readiness::Scope::ITEMS.
export const BLOCK_IDS = [
  'clinic',
  'units',
  'insurers',
  'procedures',
  'professionals',
];
export const REVIEW = 'review';

// 0 = Sunday … 6 = Saturday (ClinicUnit::BusinessHour#weekday).
export const WEEKDAYS = [0, 1, 2, 3, 4, 5, 6];
// The bulk panel lists the days as a work week: "Seg … Dom".
export const WORK_WEEK_ORDER = [1, 2, 3, 4, 5, 6, 0];
export const MON_TO_FRI = [1, 2, 3, 4, 5];
export const MON_TO_SAT = [1, 2, 3, 4, 5, 6];
export const DEFAULT_OPENS = '08:00';
export const DEFAULT_CLOSES = '18:00';
export const CLINIC_EMAIL_MAX = 100;
export const INSTAGRAM_PREFIX = 'https://www.instagram.com/';
export const PHONE_SECTOR = 'Atendimento';

export const onlyDigits = value => String(value ?? '').replace(/\D/g, '');

// (11) 3456-7890 / (11) 98877-6655, typed progressively.
export const formatPhone = value => {
  const d = onlyDigits(value).slice(0, 11);
  if (d.length <= 2) return d.length ? `(${d}` : '';
  if (d.length <= 6) return `(${d.slice(0, 2)}) ${d.slice(2)}`;
  if (d.length <= 10)
    return `(${d.slice(0, 2)}) ${d.slice(2, 6)}-${d.slice(6)}`;
  return `(${d.slice(0, 2)}) ${d.slice(2, 7)}-${d.slice(7)}`;
};

export const formatCep = value => {
  const d = onlyDigits(value).slice(0, 8);
  return d.length <= 5 ? d : `${d.slice(0, 5)}-${d.slice(5)}`;
};

// Only the handle of whatever was saved: "@dra.maria", "instagram.com/dra.maria", a full URL…
export const parseInstagramHandle = value =>
  String(value ?? '')
    .trim()
    .replace(/^https?:\/\//i, '')
    .replace(/^www\./i, '')
    .replace(/^(m\.)?instagram\.com\//i, '')
    .split(/[?#]/)[0]
    .replace(/\/+$/, '')
    .replace(/^@+/, '');

export const buildInstagramUrl = handle => {
  const parsed = parseInstagramHandle(handle);
  return parsed ? `${INSTAGRAM_PREFIX}${parsed}` : '';
};

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

/* ── Clínica ─────────────────────────────────────────────────────────── */

export const emptyClinic = () => ({
  name: '',
  email: '',
  responsible: '',
  whatsapp: '',
});

export const toClinicDraft = (clinic = {}) => ({
  name: clinic.name || '',
  email: clinic.email || '',
  responsible: clinic.responsible || '',
  whatsapp: onlyDigits(clinic.whatsapp),
});

export const isClinicComplete = clinic =>
  !!clinic.name.trim() &&
  EMAIL_REGEX.test(clinic.email.trim()) &&
  clinic.email.trim().length <= CLINIC_EMAIL_MAX &&
  !!clinic.responsible.trim() &&
  onlyDigits(clinic.whatsapp).length >= 10;

/* ── Unidades ────────────────────────────────────────────────────────── */

export const emptyHours = () =>
  WEEKDAYS.map(weekday => ({
    weekday,
    active: false,
    opens_at: DEFAULT_OPENS,
    closes_at: DEFAULT_CLOSES,
    note: '',
  }));

export const emptyUnit = () => ({
  id: null,
  name: '',
  zip_code: '',
  street: '',
  number: '',
  neighborhood: '',
  city: '',
  state: '',
  reference: '',
  phone: '',
  website_url: '',
  instagram_url: '',
  telemedicine: false,
  business_hours: emptyHours(),
  // What the API had: the wizard edits the first phone and reference and keeps the rest.
  phones: [],
  references: [],
});

// ClinicUnit JSON (api/v1/models/_clinic_unit) → the wizard's draft.
export const toUnitDraft = (unit = {}) => {
  const hours = emptyHours().map(day => {
    const saved = (unit.business_hours || []).find(
      hour => hour.weekday === day.weekday
    );
    if (!saved) return day;
    return {
      weekday: day.weekday,
      active: !!saved.active,
      opens_at: saved.opens_at || DEFAULT_OPENS,
      closes_at: saved.closes_at || DEFAULT_CLOSES,
      note: saved.note || '',
    };
  });
  const phones = (unit.phones || []).map(phone => ({ ...phone }));
  const references = [...(unit.references || [])];
  return {
    ...emptyUnit(),
    id: unit.id ?? null,
    name: unit.name || '',
    zip_code: onlyDigits(unit.zip_code),
    street: unit.street || '',
    number: unit.number || '',
    neighborhood: unit.neighborhood || '',
    city: unit.city || '',
    state: unit.state || '',
    reference: references[0] || '',
    phone: onlyDigits(phones[0]?.number),
    website_url: unit.website_url || '',
    instagram_url: unit.instagram_url || '',
    telemedicine: !!unit.telemedicine,
    business_hours: hours,
    phones,
    references,
  };
};

// The draft → ClinicUnitsController params. The first phone and reference are the wizard's;
// the others the clinic had stay. A closed day keeps no times.
export const toUnitPayload = draft => {
  const [firstPhone, ...otherPhones] = draft.phones;
  const phone = onlyDigits(draft.phone);
  const phones = phone
    ? [
        {
          sector: firstPhone?.sector || PHONE_SECTOR,
          number: phone,
          responsible: firstPhone?.responsible || '',
        },
        ...otherPhones,
      ]
    : otherPhones;
  const references = [draft.reference, ...draft.references.slice(1)]
    .map(item => item.trim())
    .filter(Boolean);
  return {
    name: draft.name.trim(),
    zip_code: onlyDigits(draft.zip_code),
    street: draft.street.trim(),
    number: draft.number.trim(),
    neighborhood: draft.neighborhood.trim(),
    city: draft.city.trim(),
    state: draft.state.trim().toUpperCase(),
    references,
    phones,
    website_url: draft.website_url.trim(),
    instagram_url: buildInstagramUrl(draft.instagram_url),
    telemedicine: draft.telemedicine,
    business_hours: draft.business_hours.map(day => ({
      weekday: day.weekday,
      active: day.active,
      opens_at: day.active ? day.opens_at : null,
      closes_at: day.active ? day.closes_at : null,
      note: day.note.trim(),
    })),
  };
};

export const isRangeValid = day =>
  !!day.opens_at && !!day.closes_at && day.opens_at < day.closes_at;

export const unitHasAddress = unit =>
  onlyDigits(unit.zip_code).length === 8 &&
  !!unit.street.trim() &&
  !!unit.number.trim() &&
  !!unit.city.trim() &&
  !!unit.state.trim();

// One channel is enough.
export const unitHasContact = unit =>
  onlyDigits(unit.phone).length >= 10 ||
  !!unit.website_url.trim() ||
  !!parseInstagramHandle(unit.instagram_url);

export const unitHasHours = unit =>
  unit.business_hours.some(day => day.active) &&
  unit.business_hours.every(day => !day.active || isRangeValid(day));

export const isUnitComplete = unit =>
  !!unit.name.trim() &&
  unitHasAddress(unit) &&
  unitHasContact(unit) &&
  unitHasHours(unit);

// "Falta o nome, o endereço completo, um contato, o horário" (only what is missing).
export const unitMissing = (unit, t) => {
  const items = [
    !unit.name.trim() && 'NAME',
    !unitHasAddress(unit) && 'ADDRESS',
    !unitHasContact(unit) && 'CONTACT',
    !unitHasHours(unit) && 'HOURS',
  ].filter(Boolean);
  if (!items.length) return '';
  return t('GUIDED_SETUP.UNIT_FORM.MISSING', {
    items: items
      .map(item => t(`GUIDED_SETUP.UNIT_FORM.MISSING_ITEMS.${item}`))
      .join(', '),
  });
};

// "Rua Peixoto Gomide, 545 · São Paulo" under a filled slot.
export const unitSlotDetail = unit =>
  [unit.street, unit.number].filter(Boolean).join(', ') +
  (unit.city ? ` · ${unit.city}` : '');

// "Rua, Nº · Bairro · Cidade - UF" in the "Endereço encontrado" box.
export const unitAddressLine = unit =>
  [
    [unit.street, unit.number].filter(Boolean).join(', '),
    unit.neighborhood,
    [unit.city, unit.state].filter(Boolean).join(' - '),
  ]
    .filter(Boolean)
    .join(' · ');

// Plan slots: the plan's units, never fewer than the units the clinic already has, at least one.
export const unitSlots = (units, planUnits) => {
  const total = Math.max(planUnits || 1, units.length, 1);
  return Array.from({ length: total }, (_, index) =>
    units[index] ? toUnitDraft(units[index]) : null
  );
};

export const readyUnits = slots =>
  slots.filter(slot => slot && isUnitComplete(slot)).length;

/* ── Horários ────────────────────────────────────────────────────────── */

// Quick fill and the bulk panel: opens the given days with the time (and the note, if given).
// The other days stay as they are.
export const applyHours = (hours, days, opensAt, closesAt, note) =>
  hours.map(day =>
    days.includes(day.weekday)
      ? {
          ...day,
          active: true,
          opens_at: opensAt,
          closes_at: closesAt,
          ...(note !== undefined && note.trim() ? { note: note.trim() } : {}),
        }
      : day
  );

/* ── Blocos ──────────────────────────────────────────────────────────── */

// "Progresso geral": completed blocks over five (0, 20 … 100); the review counts as 100.
export const progressOf = (completed, current) =>
  current === REVIEW
    ? 100
    : Math.round((completed.length / BLOCK_IDS.length) * 100);

export const indexOf = id =>
  id === REVIEW ? BLOCK_IDS.length : BLOCK_IDS.indexOf(id);

// A block is unlocked up to the first one not completed, and always the one open.
export const isUnlocked = (id, completed, current) => {
  const firstOpen = BLOCK_IDS.findIndex(block => !completed.includes(block));
  const limit = Math.max(
    firstOpen === -1 ? BLOCK_IDS.length : firstOpen,
    indexOf(current)
  );
  return indexOf(id) <= limit;
};

// Where the wizard opens: the block asked for (checklist item) or Clínica. Without a ready unit,
// a block after Unidades opens Unidades (insurers, procedures and professionals point at units).
export const startBlock = (requested, slots) => {
  const block = BLOCK_IDS.includes(requested) ? requested : 'clinic';
  const hasReadyUnit = readyUnits(slots) > 0;
  return !hasReadyUnit && indexOf(block) > indexOf('units') ? 'units' : block;
};

// The blocks already done when the wizard opens (the resume): read from the saved data.
export const initiallyCompleted = ({ clinic, slots, catalog }) =>
  [
    isClinicComplete(clinic) && 'clinic',
    slots.every(slot => slot && isUnitComplete(slot)) && 'units',
    (catalog.insurers.length > 0 ||
      catalog.tables.length > 0 ||
      catalog.privateOnly) &&
      'insurers',
    catalog.procedures.length > 0 && 'procedures',
    catalog.professionals.length > 0 &&
      catalog.professionals.every(isProfessionalComplete) &&
      'professionals',
  ].filter(Boolean);

// The line under each block in the left list.
export const blockSummary = (id, { completed, slots, catalog }, t) => {
  const base = `GUIDED_SETUP.BLOCKS.${id.toUpperCase()}`;
  switch (id) {
    case 'clinic':
      return t(
        completed.includes(id) ? `${base}.CONFIRMED` : `${base}.TO_CONFIRM`
      );
    case 'units':
      return t(`${base}.SUMMARY`, {
        done: readyUnits(slots),
        total: slots.length,
      });
    case 'insurers': {
      if (catalog.privateOnly) return t(`${base}.PRIVATE_ONLY`);
      if (!completed.includes(id)) return t(`${base}.PRIVATE_INCLUDED`);
      const insurers = t(`${base}.COUNT`, catalog.insurers.length);
      return catalog.tables.length
        ? t(`${base}.WITH_TABLES`, {
            insurers,
            tables: t(`${base}.TABLES`, catalog.tables.length),
          })
        : insurers;
    }
    default:
      return catalog[id].length
        ? t(`${base}.COUNT`, catalog[id].length)
        : t(`${base}.NONE`);
  }
};

// What keeps "Avançar" disabled on a block ('' = can advance). Convênios always advances: each
// insurer and table only gets in complete, through its modal.
export const blockMissing = (id, { clinic, slots, catalog }, t) => {
  const base = `GUIDED_SETUP.BLOCKS.${id.toUpperCase()}`;
  if (id === 'clinic')
    return isClinicComplete(clinic) ? '' : t(`${base}.MISSING`);
  if (id === 'units') {
    const missing = slots.length - readyUnits(slots);
    return missing ? t(`${base}.MISSING`, missing) : '';
  }
  if (id === 'procedures') {
    if (!catalog.procedures.length) return t(`${base}.MISSING`);
    return catalog.procedures.every(isProcedureComplete)
      ? ''
      : t(`${base}.MISSING_INCOMPLETE`);
  }
  if (id === 'professionals') {
    if (!catalog.professionals.length) return t(`${base}.MISSING`);
    return catalog.professionals.every(isProfessionalComplete)
      ? ''
      : t(`${base}.MISSING_INCOMPLETE`);
  }
  return '';
};
