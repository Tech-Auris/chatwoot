import {
  applyHours,
  blockMissing,
  blockSummary,
  buildInstagramUrl,
  emptyUnit,
  formatCep,
  formatPhone,
  initiallyCompleted,
  isClinicComplete,
  isUnitComplete,
  isUnlocked,
  parseInstagramHandle,
  progressOf,
  startBlock,
  toUnitDraft,
  toUnitPayload,
  unitMissing,
  unitSlots,
} from '../helpers';
import {
  emptyCatalog,
  emptyInsurer,
  emptyProcedure,
  emptyProfessional,
  emptyTable,
} from '../catalog';

const t = (key, params) =>
  params === undefined ? key : `${key}:${JSON.stringify(params)}`;

const readyUnit = () => ({
  ...emptyUnit(),
  name: 'Centro',
  zip_code: '01409002',
  street: 'Rua Peixoto Gomide',
  number: '545',
  city: 'São Paulo',
  state: 'SP',
  phone: '1134567890',
  business_hours: applyHours(emptyUnit().business_hours, [1], '08:00', '18:00'),
});

const clinic = {
  name: 'Renove',
  email: 'contato@renove.com.br',
  responsible: 'Ana',
  whatsapp: '11988776655',
};

describe('guided setup helpers', () => {
  it('formats phones, CEPs and Instagram handles', () => {
    expect(formatPhone('11')).toBe('(11');
    expect(formatPhone('1134567890')).toBe('(11) 3456-7890');
    expect(formatPhone('11988776655')).toBe('(11) 98877-6655');
    expect(formatCep('01409002')).toBe('01409-002');
    expect(
      parseInstagramHandle('https://www.instagram.com/auris.ia/?x=1')
    ).toBe('auris.ia');
    expect(parseInstagramHandle('@auris')).toBe('auris');
    expect(buildInstagramUrl('@auris')).toBe('https://www.instagram.com/auris');
    expect(buildInstagramUrl('')).toBe('');
  });

  it('checks the clinic block, with the e-mail capped at 100 characters', () => {
    expect(isClinicComplete(clinic)).toBe(true);
    expect(isClinicComplete({ ...clinic, whatsapp: '119887' })).toBe(false);
    expect(isClinicComplete({ ...clinic, email: 'a@b' })).toBe(false);
    expect(
      isClinicComplete({ ...clinic, email: `${'a'.repeat(95)}@b.com.br` })
    ).toBe(false);
    expect(blockMissing('clinic', { clinic: { ...clinic, name: '' } }, t)).toBe(
      'GUIDED_SETUP.BLOCKS.CLINIC.MISSING'
    );
  });

  it('validates a unit and lists only what is missing', () => {
    expect(isUnitComplete(readyUnit())).toBe(true);
    expect(
      isUnitComplete({ ...readyUnit(), phone: '', website_url: 'x.com' })
    ).toBe(true);
    const unit = { ...readyUnit(), name: '', phone: '' };
    expect(unitMissing(unit, t)).toBe(
      'GUIDED_SETUP.UNIT_FORM.MISSING:{"items":"GUIDED_SETUP.UNIT_FORM.MISSING_ITEMS.NAME, GUIDED_SETUP.UNIT_FORM.MISSING_ITEMS.CONTACT"}'
    );
    const badHours = applyHours(
      readyUnit().business_hours,
      [2],
      '18:00',
      '08:00'
    );
    expect(isUnitComplete({ ...readyUnit(), business_hours: badHours })).toBe(
      false
    );
    expect(unitMissing(readyUnit(), t)).toBe('');
  });

  it('quick-fills hours, keeping the other days and the notes unless one is given', () => {
    const hours = emptyUnit().business_hours;
    hours[0].note = 'plantão';
    const filled = applyHours(hours, [1, 2, 3, 4, 5], '08:00', '18:00');
    expect(filled.filter(day => day.active).map(day => day.weekday)).toEqual([
      1, 2, 3, 4, 5,
    ]);
    const bulk = applyHours(filled, [0, 1], '09:00', '12:00', ' exames ');
    expect(bulk[0]).toMatchObject({
      active: true,
      opens_at: '09:00',
      note: 'exames',
    });
    expect(bulk[2]).toMatchObject({ opens_at: '08:00', note: '' });
  });

  it('maps a unit to the draft and back, keeping the other phones and references', () => {
    const draft = toUnitDraft({
      id: 7,
      name: 'Centro',
      zip_code: '01409-002',
      phones: [
        { sector: 'Recepção', number: '1133334444', responsible: 'Bia' },
        { sector: 'Exames', number: '1155556666', responsible: '' },
      ],
      references: ['Perto do metrô', 'Prédio azul'],
      business_hours: [
        {
          weekday: 1,
          active: true,
          opens_at: '07:00',
          closes_at: '12:00',
          note: '',
        },
      ],
    });
    expect(draft).toMatchObject({
      id: 7,
      zip_code: '01409002',
      phone: '1133334444',
      reference: 'Perto do metrô',
    });
    expect(draft.business_hours[1]).toMatchObject({
      active: true,
      opens_at: '07:00',
    });
    expect(draft.business_hours[0]).toMatchObject({
      active: false,
      opens_at: '08:00',
    });

    const payload = toUnitPayload({
      ...draft,
      phone: '11977778888',
      instagram_url: '@renove',
    });
    expect(payload.phones).toEqual([
      { sector: 'Recepção', number: '11977778888', responsible: 'Bia' },
      { sector: 'Exames', number: '1155556666', responsible: '' },
    ]);
    expect(payload.references).toEqual(['Perto do metrô', 'Prédio azul']);
    expect(payload.instagram_url).toBe('https://www.instagram.com/renove');
    expect(payload.business_hours[0]).toMatchObject({
      active: false,
      opens_at: null,
    });
    expect(payload.business_hours[1]).toMatchObject({
      active: true,
      opens_at: '07:00',
    });

    expect(
      toUnitPayload({ ...emptyUnit(), phone: '1134567890' }).phones
    ).toEqual([
      { sector: 'Atendimento', number: '1134567890', responsible: '' },
    ]);
  });

  it('opens one slot per contracted unit, never fewer than the existing units', () => {
    expect(unitSlots([], undefined)).toEqual([null]);
    expect(
      unitSlots([{ id: 1, name: 'A' }], 3).map(slot => slot?.id ?? null)
    ).toEqual([1, null, null]);
    expect(unitSlots([{ id: 1 }, { id: 2 }], 1)).toHaveLength(2);
  });

  it('computes the progress, the unlocked blocks and where the wizard starts', () => {
    expect(progressOf(['clinic', 'units'], 'insurers')).toBe(40);
    expect(progressOf(['clinic'], 'review')).toBe(100);
    expect(isUnlocked('units', ['clinic'], 'clinic')).toBe(true);
    expect(isUnlocked('insurers', ['clinic'], 'clinic')).toBe(false);
    expect(isUnlocked('procedures', ['clinic'], 'procedures')).toBe(true);
    expect(startBlock('', [null])).toBe('clinic');
    expect(startBlock('procedures', [null])).toBe('units');
    expect(startBlock('procedures', [readyUnit()])).toBe('procedures');
  });

  it('reads the completed blocks and the summaries from the saved data', () => {
    const catalog = {
      ...emptyCatalog(),
      privateOnly: true,
      procedures: [emptyProcedure(), emptyProcedure(), emptyProcedure()],
    };
    const completed = initiallyCompleted({
      clinic,
      slots: [readyUnit(), null],
      catalog,
    });
    expect(completed).toEqual(['clinic', 'insurers', 'procedures']);

    const data = { completed, slots: [readyUnit(), null], catalog };
    expect(blockSummary('clinic', data, t)).toBe(
      'GUIDED_SETUP.BLOCKS.CLINIC.CONFIRMED'
    );
    expect(blockSummary('units', data, t)).toBe(
      'GUIDED_SETUP.BLOCKS.UNITS.SUMMARY:{"done":1,"total":2}'
    );
    expect(blockSummary('insurers', data, t)).toBe(
      'GUIDED_SETUP.BLOCKS.INSURERS.PRIVATE_ONLY'
    );
    expect(blockSummary('procedures', data, t)).toBe(
      'GUIDED_SETUP.BLOCKS.PROCEDURES.COUNT:3'
    );
    expect(blockSummary('professionals', data, t)).toBe(
      'GUIDED_SETUP.BLOCKS.PROFESSIONALS.NONE'
    );
    expect(blockMissing('units', { slots: [readyUnit(), null] }, t)).toBe(
      'GUIDED_SETUP.BLOCKS.UNITS.MISSING:1'
    );
  });

  it('summarizes Convênios with the insurers and tables once the block is done', () => {
    const catalog = {
      ...emptyCatalog(),
      insurers: [emptyInsurer()],
      tables: [emptyTable(), emptyTable()],
    };
    expect(blockSummary('insurers', { completed: [], catalog }, t)).toBe(
      'GUIDED_SETUP.BLOCKS.INSURERS.PRIVATE_INCLUDED'
    );
    expect(
      blockSummary('insurers', { completed: ['insurers'], catalog }, t)
    ).toBe(
      'GUIDED_SETUP.BLOCKS.INSURERS.WITH_TABLES:{"insurers":"GUIDED_SETUP.BLOCKS.INSURERS.COUNT:1","tables":"GUIDED_SETUP.BLOCKS.INSURERS.TABLES:2"}'
    );
    expect(blockMissing('insurers', { catalog }, t)).toBe('');
  });

  it('needs a procedure and valid professionals to leave blocks 4 and 5', () => {
    const catalog = emptyCatalog();
    expect(blockMissing('procedures', { catalog }, t)).toBe(
      'GUIDED_SETUP.BLOCKS.PROCEDURES.MISSING'
    );
    expect(blockMissing('professionals', { catalog }, t)).toBe(
      'GUIDED_SETUP.BLOCKS.PROFESSIONALS.MISSING'
    );

    catalog.procedures.push(emptyProcedure());
    expect(blockMissing('procedures', { catalog }, t)).toBe(
      'GUIDED_SETUP.BLOCKS.PROCEDURES.MISSING_INCOMPLETE'
    );
    catalog.procedures[0].duration_minutes = 30;
    catalog.procedures[0].price_cents = 15000;
    const professional = {
      ...emptyProfessional([1]),
      name: 'Helena',
      specialties: ['Dermatologia'],
    };
    catalog.professionals.push(professional, emptyProfessional());
    expect(blockMissing('procedures', { catalog }, t)).toBe('');
    expect(blockMissing('professionals', { catalog }, t)).toBe(
      'GUIDED_SETUP.BLOCKS.PROFESSIONALS.MISSING_INCOMPLETE'
    );
    expect(
      initiallyCompleted({ clinic, slots: [readyUnit()], catalog })
    ).not.toContain('professionals');

    catalog.professionals.pop();
    expect(blockMissing('professionals', { catalog }, t)).toBe('');
    expect(
      initiallyCompleted({ clinic, slots: [readyUnit()], catalog })
    ).toContain('professionals');
  });
});
