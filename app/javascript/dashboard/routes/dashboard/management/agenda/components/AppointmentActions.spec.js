import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import AppointmentDialog from './AppointmentDialog.vue';
import AppointmentFormDialog from './AppointmentFormDialog.vue';
import NativeAgendaAPI from 'dashboard/api/nativeAgenda';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: '1' } }),
}));
vi.mock('dashboard/api/nativeAgenda', () => ({
  default: {
    act: vi.fn(() => Promise.resolve({ data: {} })),
    create: vi.fn(),
    update: vi.fn(),
    slots: vi.fn(() => Promise.resolve({ data: { payload: [] } })),
  },
}));
vi.mock('dashboard/api/clinicUnitRecords', () => ({
  default: { list: vi.fn(() => Promise.resolve({ data: { payload: [] } })) },
}));
vi.mock('dashboard/api/patients', () => ({ default: { list: vi.fn() } }));

const DialogStub = {
  props: ['confirmButtonLabel', 'title'],
  emits: ['confirm'],
  methods: { open: vi.fn(), close: vi.fn() },
  template:
    '<div><slot /><button class="confirm" @click="$emit(\'confirm\')">confirm</button></div>',
};
const ButtonStub = {
  props: ['label', 'disabled'],
  emits: ['click'],
  template:
    '<button :data-label="label" :disabled="disabled" @click="$emit(\'click\')">{{ label }}</button>',
};
const global = {
  stubs: {
    Dialog: DialogStub,
    Button: ButtonStub,
    RouterLink: { template: '<a><slot /></a>' },
  },
};

const appointment = {
  id: '10',
  appointment_id: 10,
  starts_at: '2026-12-21T09:00:00-03:00',
  ends_at: '2026-12-21T09:30:00-03:00',
  patient_name: 'Maria',
  professional_id: '5',
  clinic_unit_id: 3,
  status: 'scheduled',
  editable: true,
  created_via: 'reception',
};

const click = (wrapper, label) =>
  wrapper.find(`[data-label="${label}"]`).trigger('click');

describe('AppointmentDialog actions', () => {
  beforeEach(() => NativeAgendaAPI.act.mockClear());

  it('confirms an appointment the Agenda can change', async () => {
    const wrapper = mount(AppointmentDialog, { global });
    wrapper.vm.open(appointment);
    await flushPromises();

    await click(wrapper, 'AGENDA.ACTIONS.CONFIRM');
    await flushPromises();

    expect(NativeAgendaAPI.act).toHaveBeenCalledWith(10, 'confirm', {});
    expect(wrapper.emitted('changed')).toHaveLength(1);
  });

  it('cancels only with a reason', async () => {
    const wrapper = mount(AppointmentDialog, { global });
    wrapper.vm.open(appointment);
    await flushPromises();

    await click(wrapper, 'AGENDA.ACTIONS.CANCEL');
    expect(
      wrapper.find('[data-label="AGENDA.ACTIONS.CONFIRM_CANCEL"]').attributes()
    ).toHaveProperty('disabled');

    await wrapper.find('input').setValue('Paciente viajou');
    await click(wrapper, 'AGENDA.ACTIONS.CONFIRM_CANCEL');

    expect(NativeAgendaAPI.act).toHaveBeenCalledWith(10, 'cancel', {
      reason: 'Paciente viajou',
    });
  });

  it("shows no action on an appointment from the clinic's system", async () => {
    const wrapper = mount(AppointmentDialog, { global });
    wrapper.vm.open({ ...appointment, editable: false });
    await flushPromises();

    expect(wrapper.text()).toContain('AGENDA.APPOINTMENT.MIRRORED');
    expect(wrapper.find('[data-label="AGENDA.ACTIONS.CONFIRM"]').exists()).toBe(
      false
    );
  });
});

describe('AppointmentFormDialog', () => {
  it('offers the walk-in after a refused time and sends it', async () => {
    NativeAgendaAPI.act
      .mockRejectedValueOnce({
        response: { data: { code: 'conflict', error: 'Ocupado' } },
      })
      .mockResolvedValueOnce({ data: {} });
    const wrapper = mount(AppointmentFormDialog, {
      props: {
        units: [{ id: 3, name: 'Centro', timezone: 'America/Sao_Paulo' }],
        professionals: [{ id: '5', name: 'Dra. Ana', clinic_unit_ids: [3] }],
      },
      global,
    });
    wrapper.vm.open({ mode: 'reschedule', appointment });
    await flushPromises();

    await wrapper.find('.confirm').trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain('Ocupado');

    await wrapper.find('input[type="checkbox"]').setValue(true);
    await wrapper.find('.confirm').trigger('click');
    await flushPromises();

    expect(NativeAgendaAPI.act).toHaveBeenLastCalledWith(10, 'reschedule', {
      starts_at: '2026-12-21T12:00:00.000Z',
      walk_in: true,
    });
    expect(wrapper.emitted('saved')).toHaveLength(1);
  });
});
