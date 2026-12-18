import { describe, it, expect } from 'vitest';
import {
  DEFAULT_LAYOUT,
  GUEST_DESKS,
  seatedDrop,
  withGuests,
} from '../engine/layout';

describe('agents the clinic created on the map', () => {
  const clinic = {
    persona: 'financeiro_ab12',
    name: 'Financeiro',
    origin: 'clinic',
    desk: { slot: 2 },
    avatar: { sheet: '8_pessoas/pessoa_05.png' },
  };

  it('gives each one a seat in the corridor, with its look and name', () => {
    const layout = withGuests(DEFAULT_LAYOUT, [
      { persona: 'manager', origin: 'auris' },
      clinic,
    ]);

    expect(layout.team.financeiro_ab12).toEqual({
      ...GUEST_DESKS[1],
      sheet: '8_pessoas/pessoa_05.png',
      name: 'Financeiro',
    });
    expect(layout.team.manager).toBe(DEFAULT_LAYOUT.team.manager);
  });

  it('keeps the layout as it is without clinic agents', () => {
    expect(withGuests(DEFAULT_LAYOUT, [{ persona: 'manager' }])).toBe(
      DEFAULT_LAYOUT
    );
  });

  it('never seats them lower like the Auris desks', () => {
    expect(seatedDrop('financeiro_ab12', { x: 1, y: 1 })).toBe(0);
  });
});
