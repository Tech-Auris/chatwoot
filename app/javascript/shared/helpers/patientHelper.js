// Patient data (Patient): CPF, birth date, phone. isValidCpf mirrors BrDocumentChecksum on the server.

const cpfDigits = value => String(value || '').replace(/\D/g, '');

const checkDigit = (digits, weight) => {
  const sum = digits
    .split('')
    .reduce(
      (total, digit, index) => total + Number(digit) * (weight - index),
      0
    );
  const rest = (sum * 10) % 11;
  return rest === 10 ? 0 : rest;
};

export const isValidCpf = value => {
  const digits = cpfDigits(value);
  if (digits.length !== 11 || new Set(digits).size === 1) return false;
  return (
    checkDigit(digits.slice(0, 9), 10) === Number(digits[9]) &&
    checkDigit(digits.slice(0, 10), 11) === Number(digits[10])
  );
};

// "52998224725" → "529.982.247-25", formatting as the user types.
export const formatCpf = value =>
  cpfDigits(value)
    .slice(0, 11)
    .replace(/(\d{3})(\d)/, '$1.$2')
    .replace(/(\d{3})\.(\d{3})(\d)/, '$1.$2.$3')
    .replace(/\.(\d{3})(\d{1,2})$/, '.$1-$2');

// "1990-03-01" → { date: "01/03/1990", age: 36 }, the age on `today`.
export const describeBirthDate = (isoDate, today = new Date()) => {
  const [year, month, day] = String(isoDate || '')
    .split('-')
    .map(Number);
  if (!year || !month || !day) return null;
  const hadBirthday =
    today.getMonth() + 1 > month ||
    (today.getMonth() + 1 === month && today.getDate() >= day);
  return {
    date: `${String(day).padStart(2, '0')}/${String(month).padStart(2, '0')}/${year}`,
    age: today.getFullYear() - year - (hadBirthday ? 0 : 1),
  };
};

// "(11) 99999-8888" → "+5511999998888": without "+" and a country code the number is Brazilian.
export const normalizePhone = value => {
  const text = String(value || '').trim();
  const digits = text.replace(/\D/g, '');
  if (!digits) return null;
  return text.startsWith('+') || digits.length > 11
    ? `+${digits}`
    : `+55${digits}`;
};

// The medical record fields of the Prontuário Auris (Padrão plan), with the API names.
export const MEDICAL_RECORD_FIELDS = {
  sex: 'sex',
  socialName: 'social_name',
  zipCode: 'zip_code',
  street: 'street',
  addressNumber: 'address_number',
  complement: 'complement',
  neighborhood: 'neighborhood',
  city: 'city',
  state: 'state',
  alerts: 'alerts',
};

// The API patient (Supabase `patient` names) as the form edits it, and back.
export const toPatientForm = (patient = {}, canViewPii = true) => ({
  ...Object.fromEntries(
    Object.entries(MEDICAL_RECORD_FIELDS).map(([key, field]) => [
      key,
      patient[field] || '',
    ])
  ),
  recordNumber: patient.record_number || null,
  key: patient.id,
  id: patient.id,
  contactId: patient.contact_id || null,
  name: patient.full_name || '',
  cpf: canViewPii ? formatCpf(patient.cpf) : patient.cpf || '',
  birthDate: patient.birth_date || '',
  phoneNumber: patient.phone_number || '',
  email: patient['e-mail'] || '',
  healthInsurance: patient.health_insurance || '',
  erpPatientId: patient.patient_id_ERP || '',
  patientNotes: patient.info || '',
});

// `withMedicalRecord` (Padrão plan) also sends the medical record fields.
export const toPatientPayload = (form, withMedicalRecord = false) => ({
  ...(withMedicalRecord &&
    Object.fromEntries(
      Object.entries(MEDICAL_RECORD_FIELDS).map(([key, field]) => [
        field,
        form[key] || null,
      ])
    )),
  contact_id: form.contactId,
  full_name: form.name.trim(),
  cpf: form.cpf,
  birth_date: form.birthDate || null,
  phone_number: normalizePhone(form.phoneNumber),
  'e-mail': form.email.trim() || null,
  health_insurance: form.healthInsurance,
  patient_id_ERP: form.erpPatientId,
  info: form.patientNotes,
});
