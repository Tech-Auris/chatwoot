// Mirrors ClinicUnit (app/models/clinic_unit.rb): the Dashboard limits and the allowed values.
export const WEEKDAYS = [0, 1, 2, 3, 4, 5, 6];
export const POLICY_STATES = ['rules', 'none', 'unset'];
export const INSURANCE_ACCEPTANCES = ['listed', 'all', 'none', 'unset'];
export const PAYMENT_METHODS = ['pix', 'card', 'card_installments', 'cash'];
export const PRICE_STATES = ['amount', 'on_request', 'free', 'unset'];

// "350,00" ⇄ 35000 cents.
export const toCents = value => {
  const number = Number(String(value).replace(/\./g, '').replace(',', '.'));
  return Number.isFinite(number) && number > 0
    ? Math.round(number * 100)
    : null;
};
export const fromCents = cents =>
  cents ? (cents / 100).toFixed(2).replace('.', ',') : '';
export const BOOKING_FIELDS = [
  'full_name',
  'cpf',
  'birth_date',
  'zip_code',
  'email',
  'rg',
  'insurance_card',
  'address',
];
export const INFRASTRUCTURE_ITEMS = [
  'free_parking',
  'paid_parking',
  'accessibility',
  'waiting_room',
  'wifi',
  'breakfast',
  'kids_area',
  'usb_chargers',
  'pet_friendly',
];
export const DIFFERENTIAL_CATEGORIES = [
  'tradition',
  'reference',
  'team',
  'credibility',
  'experience',
  'specialization',
  'result',
  'other',
];
export const LIMITS = {
  references: 3,
  rules: 10,
  differentials: 20,
  differentialText: 250,
};
// 0 to 60 in steps of 5; '' is "não informado".
export const MINUTE_OPTIONS = Array.from({ length: 13 }, (_, i) => i * 5);

const LIST_FIELDS = [
  'references',
  'other_scope_items',
  'not_performed',
  'required_booking_fields',
  'custom_booking_fields',
  'critical_rules',
  'specific_rules',
  'rescheduling_rules',
  'cancellation_rules',
  'no_show_rules',
  'patient_guidance',
];
const MINUTE_FIELDS = [
  'arrival_advance_minutes',
  'min_booking_notice_minutes',
  'late_tolerance_minutes',
];

const businessHoursFor = (hours = []) =>
  WEEKDAYS.map(weekday => {
    const hour = hours.find(item => item.weekday === weekday) || {};
    return {
      weekday,
      active: !!hour.active,
      opens_at: hour.opens_at || '',
      closes_at: hour.closes_at || '',
      note: hour.note || '',
    };
  });

export const toForm = (unit = {}) => ({
  name: unit.name || '',
  integration_code: unit.integration_code || '',
  integration_name: unit.integration_name || '',
  email: unit.email || '',
  zip_code: unit.zip_code || '',
  street: unit.street || '',
  number: unit.number || '',
  complement: unit.complement || '',
  neighborhood: unit.neighborhood || '',
  city: unit.city || '',
  state: unit.state || '',
  maps_url: unit.maps_url || '',
  instagram_url: unit.instagram_url || '',
  website_url: unit.website_url || '',
  telemedicine: !!unit.telemedicine,
  phones: (unit.phones || []).map(phone => ({ ...phone })),
  infrastructure: { ...(unit.infrastructure || {}) },
  other_facilities: (unit.other_facilities || []).map(item => ({ ...item })),
  not_performed_state: unit.not_performed_state || 'unset',
  rescheduling_policy_state: unit.rescheduling_policy_state || 'unset',
  cancellation_policy_state: unit.cancellation_policy_state || 'unset',
  no_show_policy_state: unit.no_show_policy_state || 'unset',
  differentials: (unit.differentials || []).map(({ category, text }) => ({
    category,
    text,
  })),
  business_hours: businessHoursFor(unit.business_hours),
  // Read-only: comes from the procedure categories.
  scope_categories: unit.scope_categories || [],
  ...Object.fromEntries(
    LIST_FIELDS.map(field => [field, [...(unit[field] || [])]])
  ),
  ...Object.fromEntries(MINUTE_FIELDS.map(field => [field, unit[field] ?? ''])),
});

const compact = list => list.map(item => item.trim()).filter(Boolean);

export const toPayload = ({ scope_categories: _scope, ...form }) => ({
  ...form,
  ...Object.fromEntries(
    LIST_FIELDS.map(field => [field, compact(form[field])])
  ),
  ...Object.fromEntries(
    MINUTE_FIELDS.map(field => [
      field,
      form[field] === '' ? null : Number(form[field]),
    ])
  ),
  phones: form.phones.filter(phone => phone.number?.trim()),
  other_facilities: form.other_facilities.filter(item => item.name?.trim()),
  differentials: form.differentials.filter(item => item.text?.trim()),
  business_hours: form.business_hours.map(hour => ({
    ...hour,
    opens_at: hour.opens_at || null,
    closes_at: hour.closes_at || null,
  })),
});

export const PROFESSIONAL_PREFIXES = [
  '',
  'dr',
  'dra',
  'prof',
  'enfa',
  'enf',
  'fisio',
  'fono',
  'nutr',
  'psic',
];
export const AGE_SCOPES = ['all', 'range', 'unset'];
export const PROFESSIONAL_PRICE_STATES = [
  'amount',
  'on_request',
  'free',
  'covered',
  'copay',
  'not_covered',
];
export const INSURANCE_ONLY_STATES = ['covered', 'copay', 'not_covered'];
export const PROFESSIONAL_LIMITS = {
  specialties: 5,
  education: 6,
  differentials: 10,
  experiences: 5,
};

const PROFESSIONAL_LISTS = [
  'education',
  'differentials',
  'experiences',
  'symptoms',
  'conditions',
  'specialties',
];

export const toProfessionalForm = (professional = {}) => ({
  id: professional.id,
  prefix: professional.prefix || '',
  name: professional.name || '',
  integration_code: professional.integration_code || '',
  integration_name: professional.integration_name || '',
  council: professional.council || '',
  council_number: professional.council_number || '',
  council_uf: professional.council_uf || '',
  rqe: professional.rqe || '',
  age_scope: professional.age_scope || 'unset',
  min_age: professional.min_age ?? '',
  max_age: professional.max_age ?? '',
  age_note: professional.age_note || '',
  when_to_seek: professional.when_to_seek || '',
  instagram_url: professional.instagram_url || '',
  private_payment_note: professional.private_payment_note || '',
  absence_reason: professional.absence_reason || '',
  absence_note: professional.absence_note || '',
  color: professional.color || '',
  active: professional.active ?? true,
  // The login (Acesso tab) is changed on its own endpoint, never saved with the form.
  access: professional.access || { status: 'none', email: null },
  units: (professional.units || []).map(unit => ({
    ...unit,
    schedules: unit.schedules.map(item => ({ ...item })),
    insurers: unit.insurers.map(item => ({ ...item })),
  })),
  ...Object.fromEntries(
    PROFESSIONAL_LISTS.map(field => [field, [...(professional[field] || [])]])
  ),
});

const ageOrNull = value => (value === '' ? null : Number(value));

// Units other than the one edited go with their id only, so their schedule and insurers stay.
export const toProfessionalPayload = ({ access, ...form }, unitId) => ({
  ...form,
  ...Object.fromEntries(
    PROFESSIONAL_LISTS.map(field => [field, compact(form[field])])
  ),
  min_age: ageOrNull(form.min_age),
  max_age: ageOrNull(form.max_age),
  units: form.units.map(unit =>
    unit.clinic_unit_id === unitId
      ? {
          ...unit,
          schedules: unit.schedules.filter(
            item => item.starts_at && item.ends_at
          ),
        }
      : { clinic_unit_id: unit.clinic_unit_id }
  ),
});

// Insurers the professional takes in the unit, by the unit rule and their own.
export const takenInsurers = (insurers, unitAcceptance, link) => {
  if (!link || unitAcceptance === 'none') return [];
  return insurers.filter(insurer => {
    const rule = link.insurers.find(
      item => item.clinic_insurer_id === insurer.id
    );
    if (!insurer.active || rule?.excluded) return false;
    return link.insurers_scope === 'all' || !!rule;
  });
};
