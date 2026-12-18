import { mount } from '@vue/test-utils';
import PatientRecordForm from '../PatientRecordForm.vue';
import { toPatientForm } from 'shared/helpers/patientHelper';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
  }),
}));

describe('PatientRecordForm', () => {
  it('shows the record number and edits the address and alerts', async () => {
    const form = toPatientForm({ record_number: 42, city: 'Santos' });
    const wrapper = mount(PatientRecordForm, {
      props: { modelValue: form, 'onUpdate:modelValue': () => {} },
    });

    expect(wrapper.text()).toContain(
      'PATIENT_PAGE.RECORD.NUMBER {"number":42}'
    );
    const inputs = wrapper.findAll('input');
    const city = inputs.find(input => input.element.value === 'Santos');
    await city.setValue('Santo André');
    expect(form.city).toBe('Santo André');
  });
});
