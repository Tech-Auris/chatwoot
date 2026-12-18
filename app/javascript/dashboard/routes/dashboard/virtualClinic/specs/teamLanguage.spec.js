import { describe, it, expect } from 'vitest';
import ptBR from 'dashboard/i18n/locale/pt_BR/virtualClinic.json';
import en from 'dashboard/i18n/locale/en/virtualClinic.json';

// Auris Agents is presented as a team: never "bot" or "robô" on screen.
const strings = value =>
  typeof value === 'string'
    ? [value]
    : Object.values(value || {}).flatMap(strings);

describe('Auris Agents language', () => {
  it.each([
    ['pt_BR', ptBR],
    ['en', en],
  ])('has no "bot" or "robô" in virtualClinic.json (%s)', (_, locale) => {
    const offending = strings(locale).filter(text =>
      /\b(bots?|rob[oô]s?)\b/i.test(text)
    );
    expect(offending).toEqual([]);
  });

  it('names the two views Equipe and Clínica Virtual', () => {
    expect(ptBR.VIRTUAL_CLINIC.RAIL).toEqual({
      MAP: 'Clínica Virtual',
      CHAT: 'Equipe',
    });
  });
});
