import { toForm, toPayload, toCents, fromCents } from '../helpers';

describe('clinic unit helpers', () => {
  it('fills the seven weekdays and keeps blank minutes as "não informado"', () => {
    const form = toForm({
      name: 'Centro',
      late_tolerance_minutes: null,
      business_hours: [
        { weekday: 1, active: true, opens_at: '08:00', closes_at: '18:00' },
      ],
    });

    expect(form.business_hours).toHaveLength(7);
    expect(form.business_hours[1]).toMatchObject({
      active: true,
      opens_at: '08:00',
    });
    expect(form.late_tolerance_minutes).toBe('');
    expect(form.cancellation_policy_state).toBe('unset');
  });

  it('sends null for blank minutes and drops empty lines', () => {
    const form = toForm({ name: 'Centro' });
    form.late_tolerance_minutes = '15';
    form.cancellation_rules = ['Avisar com 24h', '  '];
    form.phones = [{ sector: 'Recepção', number: '' }];

    const payload = toPayload(form);

    expect(payload.late_tolerance_minutes).toBe(15);
    expect(payload.arrival_advance_minutes).toBeNull();
    expect(payload.cancellation_rules).toEqual(['Avisar com 24h']);
    expect(payload.phones).toEqual([]);
    expect(payload.business_hours[0].opens_at).toBeNull();
  });
});

describe('price helpers', () => {
  it('converts reais typed in pt-BR to cents and back', () => {
    expect(toCents('1.250,50')).toBe(125050);
    expect(toCents('')).toBeNull();
    expect(fromCents(35000)).toBe('350,00');
  });
});
