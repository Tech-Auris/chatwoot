import { toZonedIso, zonedParts, timeOfMinutes } from './agendaTime';

describe('agendaTime', () => {
  it("turns a date and time in the unit's zone into UTC ISO", () => {
    expect(toZonedIso('2026-12-21', '09:00', 'America/Sao_Paulo')).toBe(
      '2026-12-21T12:00:00.000Z'
    );
    expect(toZonedIso('2026-12-21', '07:00', 'Asia/Tokyo')).toBe(
      '2026-12-20T22:00:00.000Z'
    );
  });

  it("reads an ISO time back in the unit's zone", () => {
    expect(zonedParts('2026-12-21T12:00:00Z', 'America/Sao_Paulo')).toEqual({
      date: '2026-12-21',
      time: '09:00',
    });
  });

  it('rounds a grid position down to the step', () => {
    expect(timeOfMinutes(9 * 60 + 22)).toBe('09:15');
    expect(timeOfMinutes(14 * 60 + 59, 30)).toBe('14:30');
  });
});
