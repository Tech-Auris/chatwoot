import {
  emptyInsurer,
  emptyProcedure,
  emptyProfessional,
  emptyTable,
  insurerMissing,
  insurersPayload,
  isProfessionalComplete,
  markSaved,
  planOptions,
  procedureMissing,
  procedurePriceLabel,
  professionalDisplayName,
  professionalMissing,
  professionalPayload,
  proceduresPayload,
  tableMissing,
  tablePriceLabel,
  tablesOfProcedure,
  toCatalogDraft,
  unlinkedProfessionals,
} from '../catalog';

const t = (key, params) =>
  params === undefined ? key : `${key}:${JSON.stringify(params)}`;

const payload = {
  private_only: false,
  price_tables: [{ name: 'Social', unit_ids: [1, 2] }],
  insurers: [
    {
      name: 'Unimed',
      notes: 'Exige guia',
      unit_ids: [1],
      all_plans: false,
      plans: ['Premium'],
    },
    {
      name: 'Amil',
      notes: '',
      unit_ids: [2],
      all_plans: true,
      all_procedures: true,
      plans: [],
    },
  ],
  category_kinds: [{ id: 3, key: 'consultations', name: 'Consultas' }],
  procedures: [
    {
      name: 'Consulta',
      unit_ids: [1, 2],
      duration_minutes: 30,
      price_state: 'amount',
      base_price_cents: 30000,
      ai_bookable: true,
      requires_specific_professional: false,
      notes: '',
      category: { kind_id: 3, name: 'Consultas' },
      table_prices: [
        {
          table: 'Social',
          price_state: 'amount',
          amount_cents: 15000,
          active: true,
        },
      ],
      coverages: [{ insurer: 'Unimed', plan: 'Premium' }],
    },
  ],
  specialties: [{ name: 'Dermatologia', pending_review: false }],
  professionals: [
    {
      id: 7,
      prefix: 'dra',
      name: 'Helena Prado',
      specialties: ['Dermatologia'],
      unit_ids: [1],
      insurers: ['Unimed'],
      procedures: [
        {
          name: 'Consulta',
          tables_off: ['Social'],
          plans: [{ insurer: 'Unimed', plan: 'Premium' }],
        },
      ],
    },
  ],
};

describe('guided setup catalog', () => {
  it('prefills the drafts and sends them back by name', () => {
    const catalog = toCatalogDraft(payload);
    const [social] = catalog.tables;
    const [unimed] = catalog.insurers;
    const [consulta] = catalog.procedures;
    const [helena] = catalog.professionals;

    expect(consulta.table_prices[social.key]).toEqual({
      amount_cents: 15000,
      on_request: false,
      inactive: false,
    });
    expect(consulta.coverages).toEqual([`${unimed.key}::Premium`]);
    expect(helena.procedures).toEqual([
      {
        procedure: consulta.key,
        tables_off: [social.key],
        plans: [`${unimed.key}::Premium`],
      },
    ]);

    expect(
      insurersPayload(catalog).insurers.map(item => item.all_procedures)
    ).toEqual([false, true]);

    social.name = 'Tabela social';
    expect(insurersPayload(catalog).price_tables).toEqual([
      { name: 'Tabela social', original_name: 'Social', unit_ids: [1, 2] },
    ]);
    markSaved(catalog.tables);
    expect(social.savedName).toBe('Tabela social');

    expect(proceduresPayload(catalog).procedures[0]).toMatchObject({
      name: 'Consulta',
      category: { kind_id: 3 },
      duration_minutes: 30,
      price_state: 'amount',
      base_price_cents: 30000,
      table_prices: [
        {
          table: 'Tabela social',
          price_state: 'amount',
          amount_cents: 15000,
          active: true,
        },
      ],
      coverages: [{ insurer: 'Unimed', plan: 'Premium' }],
    });
    expect(professionalPayload(catalog, helena)).toEqual({
      id: 7,
      prefix: 'dra',
      name: 'Helena Prado',
      specialties: ['Dermatologia'],
      unit_ids: [1],
      insurers: ['Unimed'],
      procedures: [
        {
          name: 'Consulta',
          tables_off: ['Tabela social'],
          plans: [{ insurer: 'Unimed', plan: 'Premium' }],
        },
      ],
    });
  });

  it('drops the coverages of a procedure that requires a professional and sends turned-off tables', () => {
    const catalog = toCatalogDraft(payload);
    const [consulta] = catalog.procedures;
    const [social] = catalog.tables;
    consulta.requires_professional = true;
    consulta.on_request = true;
    consulta.table_prices[social.key] = {
      amount_cents: 0,
      on_request: false,
      inactive: true,
    };
    expect(proceduresPayload(catalog).procedures[0]).toMatchObject({
      price_state: 'on_request',
      base_price_cents: null,
      ai_bookable: false,
      coverages: [],
      table_prices: [
        {
          table: 'Social',
          price_state: 'on_request',
          amount_cents: null,
          active: false,
        },
      ],
    });
    expect(tablesOfProcedure(catalog.tables, consulta)).toEqual([]);
  });

  it('validates a price table and an insurer', () => {
    const tables = [{ ...emptyTable([1]), name: 'Social' }];
    expect(tableMissing(emptyTable([1]), tables, t)).toBe(
      'GUIDED_SETUP.PRICE_TABLES.MISSING.NAME'
    );
    expect(
      tableMissing({ ...emptyTable([1]), name: 'particular' }, [], t)
    ).toBe('GUIDED_SETUP.PRICE_TABLES.MISSING.RESERVED');
    expect(
      tableMissing({ ...emptyTable([1]), name: ' social ' }, tables, t)
    ).toBe('GUIDED_SETUP.PRICE_TABLES.MISSING.DUPLICATE');
    expect(tableMissing({ ...emptyTable(), name: 'Cartão' }, tables, t)).toBe(
      'GUIDED_SETUP.PRICE_TABLES.MISSING.UNITS'
    );

    const insurer = { ...emptyInsurer([1]), name: 'Unimed' };
    expect(insurerMissing(insurer, [], t)).toBe(
      'GUIDED_SETUP.INSURERS_STEP.MISSING.PLANS'
    );
    expect(insurerMissing({ ...insurer, all_plans: true }, [], t)).toBe('');
    expect(insurerMissing({ ...insurer, plans: ['Premium'] }, [], t)).toBe('');
  });

  it('requires name, category, units, duration and the private price of a procedure', () => {
    const draft = emptyProcedure(null, [1]);
    const base = 'GUIDED_SETUP.PROCEDURES_STEP.MISSING';
    expect(procedureMissing(draft, [], t)).toBe(`${base}.NAME`);
    draft.name = 'Consulta';
    expect(
      procedureMissing(draft, [{ ...emptyProcedure(), name: 'consulta' }], t)
    ).toBe(`${base}.DUPLICATE`);
    expect(procedureMissing(draft, [], t)).toBe(`${base}.CATEGORY`);
    draft.category = { kind_id: null, name: 'Estética' };
    expect(procedureMissing(draft, [], t)).toBe(`${base}.DURATION`);
    draft.duration_minutes = 40;
    expect(procedureMissing(draft, [], t)).toBe(`${base}.PRICE`);
    draft.on_request = true;
    expect(procedureMissing(draft, [], t)).toBe('');
    draft.unit_ids = [];
    expect(procedureMissing(draft, [], t)).toBe(`${base}.UNITS`);
  });

  it('labels the prices, following the private one when a table has none', () => {
    const procedure = { ...emptyProcedure(), price_cents: 30000 };
    expect(procedurePriceLabel(procedure, t)).toMatch(/300,00/);
    expect(tablePriceLabel(procedure, 'tb', t)).toMatch(/300,00/);
    procedure.table_prices.tb = { on_request: true };
    expect(tablePriceLabel(procedure, 'tb', t)).toBe(
      'GUIDED_SETUP.PRICE.ON_REQUEST'
    );
    expect(procedurePriceLabel(emptyProcedure(), t)).toBe(
      'GUIDED_SETUP.PRICE.NONE'
    );
  });

  it('checks a professional and finds the ones without links', () => {
    const draft = emptyProfessional();
    expect(professionalMissing(draft, t)).toContain('"items"');
    expect(isProfessionalComplete(draft)).toBe(false);
    Object.assign(draft, {
      prefix: 'dra',
      name: 'Helena',
      specialties: ['Dermatologia'],
      unit_ids: [1],
    });
    expect(professionalMissing(draft, t)).toBe('');
    expect(isProfessionalComplete(draft)).toBe(true);
    expect(professionalDisplayName(draft, t)).toBe(
      'GUIDED_SETUP.PREFIXES.DRA Helena'
    );

    const insurers = [emptyInsurer()];
    expect(unlinkedProfessionals({ professionals: [draft], insurers })).toEqual(
      [{ index: 0, professional: draft, missing: ['procedures', 'insurers'] }]
    );
    expect(
      unlinkedProfessionals({ professionals: [draft], insurers: [] })[0].missing
    ).toEqual(['procedures']);
    draft.procedures = [{ procedure: 'pr-1', tables_off: [], plans: [] }];
    expect(
      unlinkedProfessionals({ professionals: [draft], insurers: [] })
    ).toEqual([]);
  });

  it('lists the plans of the insurers in the given units or keys', () => {
    const catalog = toCatalogDraft(payload);
    const [unimed, amil] = catalog.insurers;
    expect(
      planOptions(catalog.insurers, t, { unitIds: [1] }).map(item => item.id)
    ).toEqual([`${unimed.key}::Premium`]);
    expect(
      planOptions(catalog.insurers, t, { insurerKeys: [amil.key] })
    ).toEqual([
      {
        id: `${amil.key}::*`,
        label: 'GUIDED_SETUP.PLAN_ALL:{"insurer":"Amil"}',
      },
    ]);
  });
});
