import {
  isValidCpf,
  formatCpf,
  describeBirthDate,
  normalizePhone,
  toPatientForm,
  toPatientPayload,
} from '../patientHelper';

describe('patientHelper', () => {
  it('validates the CPF check digits', () => {
    expect(isValidCpf('529.982.247-25')).toBe(true);
    expect(isValidCpf('52998224725')).toBe(true);
    expect(isValidCpf('529.982.247-26')).toBe(false);
    expect(isValidCpf('111.111.111-11')).toBe(false);
    expect(isValidCpf('5299822')).toBe(false);
  });

  it('formats the CPF while typing', () => {
    expect(formatCpf('52998224725')).toBe('529.982.247-25');
    expect(formatCpf('5299822')).toBe('529.982.2');
    expect(formatCpf('529.982.247-251')).toBe('529.982.247-25');
    expect(formatCpf('')).toBe('');
  });

  it('describes the birth date with the age', () => {
    const today = new Date(2026, 11, 5);
    expect(describeBirthDate('1990-03-01', today)).toEqual({
      date: '01/03/1990',
      age: 36,
    });
    expect(describeBirthDate('1990-12-06', today)).toEqual({
      date: '06/12/1990',
      age: 35,
    });
    expect(describeBirthDate(null, today)).toBeNull();
  });

  it('normalizes the phone, Brazilian without a country code', () => {
    expect(normalizePhone('(11) 99999-8888')).toBe('+5511999998888');
    expect(normalizePhone('+1 415 555 0100')).toBe('+14155550100');
    expect(normalizePhone('')).toBeNull();
  });

  it('maps the patient to the form and back', () => {
    const form = toPatientForm({
      id: 7,
      contact_id: 3,
      full_name: 'Maria ',
      cpf: '52998224725',
      birth_date: '1990-03-01',
      phone_number: '+5511999998888',
    });
    expect(form).toMatchObject({ id: 7, contactId: 3, cpf: '529.982.247-25' });
    expect(toPatientPayload(form)).toMatchObject({
      contact_id: 3,
      full_name: 'Maria',
      cpf: '529.982.247-25',
      birth_date: '1990-03-01',
      phone_number: '+5511999998888',
      'e-mail': null,
    });
  });

  it('sends the medical record fields only on the Prontuário Auris', () => {
    const form = toPatientForm({
      full_name: 'Maria',
      record_number: 12,
      sex: 'female',
      city: 'Santos',
      alerts: 'Alergia',
    });
    expect(form).toMatchObject({
      recordNumber: 12,
      sex: 'female',
      city: 'Santos',
    });
    expect(toPatientPayload(form)).not.toHaveProperty('city');
    expect(toPatientPayload(form, true)).toMatchObject({
      sex: 'female',
      city: 'Santos',
      alerts: 'Alergia',
      street: null,
    });
  });
});
