import { mount, flushPromises } from '@vue/test-utils';
import PatientMedicalRecordDialog from '../PatientMedicalRecordDialog.vue';
import MedicalRecordsAPI from 'dashboard/api/medicalRecords';

vi.mock('dashboard/api/medicalRecords', () => ({
  default: {
    list: vi.fn(() =>
      Promise.resolve({
        data: {
          meta: { count: 1 },
          payload: [
            {
              id: 7,
              professional_name: 'Dra. Ana',
              finalized_at: '2026-12-10T14:30:00-03:00',
            },
          ],
        },
      })
    ),
  },
}));
vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
  }),
}));

const DialogStub = {
  props: ['title'],
  methods: { open: vi.fn() },
  template: '<div><h1>{{ title }}</h1><slot /></div>',
};

describe('PatientMedicalRecordDialog', () => {
  it("lists the patient's finalized entries, by whom and when, when it opens", async () => {
    const wrapper = mount(PatientMedicalRecordDialog, {
      props: { patientId: 20, recordNumber: 20 },
      global: { stubs: { Dialog: DialogStub } },
    });

    wrapper.vm.open();
    await flushPromises();

    expect(MedicalRecordsAPI.list).toHaveBeenCalledWith({
      patient_id: 20,
      page: 1,
    });
    expect(wrapper.text()).toContain(
      'CLINICAL_RECORD.PATIENT_DIALOG.TITLE_NUMBER'
    );
    expect(wrapper.text()).toContain('Dra. Ana');
  });
});
