import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import ClinicUnitsAPI from 'dashboard/api/clinicUnits';
import ClinicAiProfileAPI from 'dashboard/api/clinicAiProfile';
import ClinicUnitRecordsAPI from 'dashboard/api/clinicUnitRecords';
import Index from '../Index.vue';
import HoursTab from '../components/HoursTab.vue';
import ScopeTab from '../components/ScopeTab.vue';
import PoliciesTab from '../components/PoliciesTab.vue';
import AssistantTab from '../components/AssistantTab.vue';
import InsuranceTab from '../components/InsuranceTab.vue';
import InsurerEditor from '../components/InsurerEditor.vue';
import ProceduresTab from '../components/ProceduresTab.vue';
import { toForm } from '../helpers';

vi.mock('dashboard/api/clinicUnits');
vi.mock('dashboard/api/clinicAiProfile');
vi.mock('dashboard/api/clinicUnitRecords');
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
const routeQuery = vi.hoisted(() => ({}));
vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: () => ({ query: routeQuery }),
}));
vi.mock('dashboard/composables/store', async () => {
  const { ref } = await import('vue');
  return { useMapGetter: () => ref(() => ({ erp_enabled: false })) };
});
vi.mock('dashboard/composables/useAdmin', async () => {
  const { ref } = await import('vue');
  return { useAdmin: () => ({ isAdmin: ref(false), isManager: ref(false) }) };
});

const unit = {
  id: 1,
  name: 'Centro',
  late_tolerance_minutes: null,
  cancellation_policy_state: 'unset',
  business_hours: [],
  differentials: [],
  completeness: {
    score: 0,
    missing: [{ field: 'late_tolerance_minutes', critical: true }],
  },
};

describe('Clinic settings', () => {
  it('shows the unit read-only to an agent, with what is missing', async () => {
    ClinicUnitsAPI.get.mockResolvedValue({ data: { payload: [unit] } });
    ClinicUnitsAPI.show.mockResolvedValue({ data: { payload: unit } });

    const wrapper = mount(Index, {
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', missingWarn: false }),
        ],
        stubs: {
          SettingsLayout: {
            template: '<div><slot name="header" /><slot name="body" /></div>',
          },
          BaseSettingsHeader: {
            template: '<div><slot name="actions" /></div>',
          },
        },
      },
    });
    await flushPromises();

    expect(ClinicUnitsAPI.show).toHaveBeenCalledWith(1);
    expect(wrapper.text()).toContain('Centro');
    expect(wrapper.text()).toContain('CLINIC_SETTINGS.READ_ONLY');
    expect(wrapper.text()).toContain(
      'CLINIC_SETTINGS.COMPLETENESS.FIELDS.LATE_TOLERANCE_MINUTES'
    );
    expect(wrapper.text()).not.toContain('CLINIC_SETTINGS.SAVE');
  });

  it('opens the unit and tab asked for by the clinic overview', async () => {
    const other = { ...unit, id: 2, name: 'Anexo' };
    ClinicUnitsAPI.get.mockResolvedValue({ data: { payload: [unit, other] } });
    ClinicUnitsAPI.show.mockResolvedValue({ data: { payload: other } });
    Object.assign(routeQuery, { tab: 'HOURS', unit: '2' });

    const wrapper = mount(Index, {
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', missingWarn: false }),
        ],
        stubs: {
          SettingsLayout: {
            template: '<div><slot name="header" /><slot name="body" /></div>',
          },
          BaseSettingsHeader: { template: '<div />' },
        },
      },
    });
    await flushPromises();

    expect(ClinicUnitsAPI.show).toHaveBeenCalledWith(2);
    expect(wrapper.findComponent(HoursTab).exists()).toBe(true);
    Object.keys(routeQuery).forEach(key => delete routeQuery[key]);
  });
});

describe('Clinic unit tabs', () => {
  it.each([HoursTab, ScopeTab, PoliciesTab])('renders %#', tab => {
    const wrapper = mount(tab, {
      props: { modelValue: toForm(unit) },
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', missingWarn: false }),
        ],
      },
    });

    expect(wrapper.text()).not.toBe('');
  });
});

describe('Clinic AI assistant tab', () => {
  it('shows the assistant read-only with its tools', async () => {
    ClinicAiProfileAPI.get.mockResolvedValue({
      data: {
        payload: {
          assistant_name: 'Clara',
          objective: 'Agendar consultas',
          restrictions: ['NUNCA dar diagnóstico'],
          languages: ['pt-BR'],
          tools: [{ name: 'Agenda', enabled: true }],
        },
      },
    });

    const wrapper = mount(AssistantTab, {
      props: { disabled: true },
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', missingWarn: false }),
        ],
      },
    });
    await flushPromises();

    ['Agendar consultas', 'NUNCA dar diagnóstico', 'Agenda'].forEach(text =>
      expect(wrapper.text()).toContain(text)
    );
    expect(wrapper.find('input').element.value).toBe('Clara');
    expect(wrapper.find('input').attributes('disabled')).toBeDefined();
    expect(wrapper.find('textarea').exists()).toBe(false);
  });

  it('lets an administrator rename the secretary', async () => {
    const payload = {
      assistant_name: 'Clara',
      assistant_role: 'secretária',
      restrictions: [],
      languages: ['pt-BR'],
      tools: [],
    };
    ClinicAiProfileAPI.get.mockResolvedValue({ data: { payload } });
    ClinicAiProfileAPI.updateName.mockResolvedValue({
      data: { payload: { ...payload, assistant_name: 'Joana' } },
    });

    const wrapper = mount(AssistantTab, {
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', missingWarn: false }),
        ],
      },
    });
    await flushPromises();
    await wrapper.find('input').setValue(' Joana ');
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'CLINIC_SETTINGS.SAVE')
      .trigger('click');
    await flushPromises();

    expect(ClinicAiProfileAPI.updateName).toHaveBeenCalledWith('Joana');
    expect(wrapper.find('input').element.value).toBe('Joana');
  });
});

describe('Clinic insurance tab', () => {
  it('lists the insurers with their plan rule and the excluded plans', async () => {
    ClinicUnitRecordsAPI.list.mockImplementation((_unitId, kind) =>
      Promise.resolve({
        data: {
          payload:
            kind === 'insurers'
              ? [
                  {
                    id: 3,
                    name: 'Unimed',
                    plans_scope: 'all',
                    active: true,
                    plans: [{ id: 9, name: 'Básico', excluded: true }],
                  },
                ]
              : [],
        },
      })
    );

    const wrapper = mount(InsuranceTab, {
      props: { unit: { id: 1, insurance_acceptance: 'listed' } },
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', missingWarn: false }),
        ],
      },
    });
    await flushPromises();

    expect(ClinicUnitRecordsAPI.list).toHaveBeenCalledWith(1, 'insurers');
    expect(wrapper.text()).toContain('Unimed');
    expect(wrapper.text()).toContain(
      'CLINIC_SETTINGS.INSURANCE.PLANS_SCOPE.ALL'
    );
  });
});

describe('Clinic insurer editor', () => {
  it('covers every procedure of the unit and adds and removes the exceptions', async () => {
    const wrapper = mount(InsurerEditor, {
      props: {
        insurer: {
          id: 3,
          name: 'Unimed',
          plans_scope: 'all',
          procedures_scope: 'all',
          active: true,
          plans: [],
          procedure_exclusions: [
            { id: 11, clinic_procedure_id: 5, procedure_name: 'RM do pé' },
          ],
        },
        procedures: [
          { id: 5, name: 'RM do pé', active: true },
          { id: 6, name: 'Ultrassom', active: true },
          { id: 7, name: 'Raio-X', active: false },
        ],
      },
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', missingWarn: false }),
        ],
      },
    });

    expect(wrapper.text()).toContain('RM do pé');
    const picker = wrapper.findAll('select').at(-1);
    expect(
      picker.findAll('option:not([disabled])').map(option => option.text())
    ).toEqual(['Ultrassom']);

    await picker.setValue('6');
    await wrapper
      .find('[aria-label="CLINIC_SETTINGS.INSURANCE.REMOVE_EXCLUSION"]')
      .trigger('click');
    const save = wrapper
      .findAll('button')
      .find(button => button.text() === 'CLINIC_SETTINGS.SAVE');
    await save.trigger('click');

    const [payload] = wrapper.emitted('save')[0];
    expect(payload.procedures_scope).toBe('all');
    expect(payload.procedure_exclusions).toEqual([
      { clinic_procedure_id: 6, notes: '' },
      { id: 11, _destroy: true },
    ]);
  });
});

describe('Clinic procedures tab', () => {
  it('flags active procedures without a duration and shows the price state', async () => {
    ClinicUnitRecordsAPI.list.mockImplementation((_unitId, kind) =>
      Promise.resolve({
        data:
          kind === 'procedure_categories'
            ? { payload: [], kinds: [{ id: 1, name: 'Consultas' }] }
            : {
                payload: [
                  {
                    id: 5,
                    name: 'Ultrassom',
                    duration_minutes: null,
                    price_state: 'on_request',
                    active: true,
                  },
                ],
              },
      })
    );

    const wrapper = mount(ProceduresTab, {
      props: { unit: { id: 1 } },
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', missingWarn: false }),
        ],
        stubs: { ProcedureEditor: true },
      },
    });
    await flushPromises();

    expect(wrapper.text()).toContain('Ultrassom');
    expect(wrapper.text()).toContain(
      'CLINIC_SETTINGS.PROCEDURES.WITHOUT_DURATION'
    );
    expect(wrapper.text()).toContain(
      'CLINIC_SETTINGS.PROCEDURES.PRICE_STATE.ON_REQUEST'
    );
  });
});
