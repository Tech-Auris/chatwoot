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
