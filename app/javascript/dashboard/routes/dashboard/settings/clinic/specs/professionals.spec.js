import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import ProfessionalsAPI from 'dashboard/api/professionals';
import ClinicUnitRecordsAPI from 'dashboard/api/clinicUnitRecords';
import ProfessionalsTab from '../components/ProfessionalsTab.vue';
import ProfessionalPrices from '../components/ProfessionalPrices.vue';
import {
  takenInsurers,
  toProfessionalForm,
  toProfessionalPayload,
} from '../helpers';

vi.mock('dashboard/api/professionals');
vi.mock('dashboard/api/clinicUnitRecords');
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useErpPlan', async () => {
  const { computed } = await import('vue');
  return {
    useErpPlan: () => ({
      isPadrao: computed(() => false),
      isFree: computed(() => true),
    }),
  };
});
vi.mock('dashboard/composables/store', async () => {
  const { ref } = await import('vue');
  return { useMapGetter: () => ref(() => ({ erp_enabled: false })) };
});

const global = {
  plugins: [createI18n({ legacy: false, locale: 'en', missingWarn: false })],
};

const unitLink = (clinicUnitId, overrides = {}) => ({
  clinic_unit_id: clinicUnitId,
  insurers_scope: 'all',
  schedules: [{ weekday: 1, starts_at: '08:00', ends_at: '12:00', note: '' }],
  insurers: [],
  ...overrides,
});

const ana = {
  id: 7,
  name: 'Ana',
  specialties: ['Cardiologia'],
  council: 'CRM',
  council_number: '123',
  active: true,
  units: [unitLink(1)],
};
const bruno = { id: 8, name: 'Bruno', specialties: [], units: [unitLink(2)] };

describe('professional helpers', () => {
  it('sends only the id of the other units, so their schedule is kept', () => {
    const form = toProfessionalForm({
      ...ana,
      units: [unitLink(1), unitLink(2)],
    });
    form.units[0].schedules.push({ weekday: 2, starts_at: '', ends_at: '' });
    form.education = [' USP ', ''];

    const payload = toProfessionalPayload(form, 1);

    expect(payload.units[0].schedules).toHaveLength(1);
    expect(payload.units[1]).toEqual({ clinic_unit_id: 2 });
    expect(payload.education).toEqual(['USP']);
    expect(payload.min_age).toBeNull();
    expect(payload).not.toHaveProperty('access');
  });

  it('works out the insurers a professional takes', () => {
    const insurers = [
      { id: 1, active: true },
      { id: 2, active: true },
      { id: 3, active: false },
    ];
    const excluded = { clinic_insurer_id: 2, excluded: true };

    expect(
      takenInsurers(insurers, 'listed', unitLink(1, { insurers: [excluded] }))
    ).toEqual([insurers[0]]);
    expect(
      takenInsurers(
        insurers,
        'listed',
        unitLink(1, {
          insurers_scope: 'listed',
          insurers: [{ clinic_insurer_id: 2, excluded: false }],
        })
      )
    ).toEqual([insurers[1]]);
    expect(takenInsurers(insurers, 'none', unitLink(1))).toEqual([]);
  });
});

describe('ProfessionalsTab', () => {
  beforeEach(() => {
    ProfessionalsAPI.getAll.mockResolvedValue({
      data: { payload: [ana, bruno], specialties: ['Cardiologia'] },
    });
    ClinicUnitRecordsAPI.list.mockResolvedValue({ data: { payload: [] } });
  });

  it('lists who works in the unit and links someone from another unit', async () => {
    ProfessionalsAPI.update.mockResolvedValue({});
    const wrapper = mount(ProfessionalsTab, {
      props: { unit: { id: 1, insurance_acceptance: 'all' } },
      global,
    });
    await flushPromises();

    expect(wrapper.text()).toContain('Ana');
    expect(wrapper.text()).toContain('Cardiologia · CRM 123');
    const listed = wrapper.findAll('button').map(button => button.text());
    expect(listed.some(text => text.includes('Bruno'))).toBe(false);
    expect(wrapper.find('select').text()).toContain('Bruno');

    await wrapper.find('select').setValue(8);
    const save = wrapper
      .findAll('button')
      .find(button => button.text() === 'CLINIC_SETTINGS.SAVE');
    await save.trigger('click');
    await flushPromises();

    expect(ProfessionalsAPI.update).toHaveBeenCalledWith(
      8,
      expect.objectContaining({
        units: [
          { clinic_unit_id: 2 },
          expect.objectContaining({ clinic_unit_id: 1, schedules: [] }),
        ],
      })
    );
  });
});

describe('ProfessionalPrices', () => {
  it('asks to save first when the professional is not in the unit yet', () => {
    const wrapper = mount(ProfessionalPrices, {
      props: { unitId: 1, saved: false },
      global,
    });

    expect(wrapper.text()).toContain(
      'CLINIC_SETTINGS.PROFESSIONALS.PRICES.SAVE_FIRST'
    );
    expect(ProfessionalsAPI.prices).not.toHaveBeenCalled();
  });

  it('saves a private line in cents', async () => {
    ProfessionalsAPI.prices.mockResolvedValue({ data: { payload: [] } });
    ProfessionalsAPI.savePrice.mockResolvedValue({
      data: {
        payload: {
          id: 3,
          clinic_procedure_id: 5,
          price_state: 'amount',
          amount_cents: 25000,
          active: true,
        },
      },
    });
    const wrapper = mount(ProfessionalPrices, {
      props: {
        professionalId: 7,
        unitId: 1,
        saved: true,
        procedures: [{ id: 5, name: 'Consulta' }],
      },
      global,
    });
    await flushPromises();

    const button = label =>
      wrapper.findAll('button').find(item => item.text() === label);
    await button('CLINIC_SETTINGS.PROFESSIONALS.PRICES.ADD').trigger('click');
    await wrapper.find('input').setValue('250');
    await button('CLINIC_SETTINGS.SAVE').trigger('click');
    await flushPromises();

    expect(ProfessionalsAPI.prices).toHaveBeenCalledWith(7, 1);
    expect(ProfessionalsAPI.savePrice).toHaveBeenCalledWith(
      7,
      1,
      expect.objectContaining({
        clinic_procedure_id: 5,
        clinic_insurer_id: null,
        price_state: 'amount',
        amount_cents: 25000,
      })
    );
  });
});
