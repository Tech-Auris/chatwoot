import { mount, flushPromises } from '@vue/test-utils';
import PatientInsurances from '../PatientInsurances.vue';
import PatientsAPI from 'dashboard/api/patients';

vi.mock('dashboard/api/patients', () => ({
  default: {
    insurances: vi.fn(),
    saveInsurance: vi.fn(() => Promise.resolve({ data: {} })),
    deleteInsurance: vi.fn(() => Promise.resolve({ data: {} })),
  },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const card = {
  id: 5,
  insurer_id: 1,
  insurance_plan_id: 2,
  insurer_name: 'Unimed',
  insurance_plan_name: 'Nacional',
  card_number: '123456',
  card_valid_until: '2020-01-31',
  holder_name: 'Ana Souza',
  primary: true,
  expired: true,
};

const mountList = (props = {}) =>
  mount(PatientInsurances, { props: { patientId: 9, ...props } });

describe('PatientInsurances', () => {
  beforeEach(() => {
    PatientsAPI.insurances.mockResolvedValue({
      data: {
        payload: [card],
        meta: {
          insurers: [
            {
              id: 1,
              name: 'Unimed',
              unit_name: 'Centro',
              plans: [{ id: 2, name: 'Nacional' }],
            },
          ],
        },
      },
    });
    PatientsAPI.saveInsurance.mockClear();
  });

  it('lists the cards, flags the expired one and reports how many there are', async () => {
    const wrapper = mountList();
    await flushPromises();

    expect(wrapper.text()).toContain('Unimed');
    expect(wrapper.text()).toContain('PATIENT_PAGE.INSURANCE.EXPIRED');
    expect(wrapper.text()).toContain('PATIENT_PAGE.INSURANCE.HOLDER_DETAIL');
    expect(wrapper.text()).toContain('PATIENT_PAGE.INSURANCE.PRIMARY');
    expect(wrapper.emitted('change')).toEqual([[1]]);
  });

  it('hides the edit actions when read-only', async () => {
    const wrapper = mountList({ readonly: true });
    await flushPromises();

    expect(wrapper.text()).not.toContain('PATIENT_PAGE.INSURANCE.ADD');
    expect(wrapper.findAll('button')).toHaveLength(0);
  });

  it('sends the holder name with the card', async () => {
    const wrapper = mountList();
    await flushPromises();
    const buttons = wrapper.findAll('button');
    await buttons[0].trigger('click');
    await flushPromises();
    const save = wrapper
      .findAll('button')
      .find(button => button.text() === 'PATIENT_PAGE.INSURANCE.SAVE');
    await save.trigger('click');
    await flushPromises();

    expect(PatientsAPI.saveInsurance).toHaveBeenCalledWith(
      9,
      expect.objectContaining({ id: 5, holder_name: 'Ana Souza' })
    );
  });
});
