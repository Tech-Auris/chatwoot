import { isValidCpf, formatCpf, describeBirthDate } from '../patientHelper';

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
});
