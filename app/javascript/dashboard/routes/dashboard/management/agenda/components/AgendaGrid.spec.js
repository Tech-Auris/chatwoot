import { describe, it, expect, vi } from 'vitest';
import { mount } from '@vue/test-utils';
import AgendaGrid from './AgendaGrid.vue';
import AppointmentDialog from './AppointmentDialog.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: '1' } }),
}));

const RouterLink = {
  name: 'RouterLink',
  props: ['to'],
  template: '<a><slot /></a>',
};

const appointment = {
  id: '10',
  starts_at: '2026-11-24T09:00:00-03:00',
  ends_at: '2026-11-24T09:30:00-03:00',
  patient_name: 'Maria Souza',
  professional_id: '25',
  professional_name: 'Dra. Ana',
  procedure_name: null,
  status: 'confirmed',
  auris_conversation_id: null,
};
const booked = { ...appointment, id: '11', auris_conversation_id: 42 };
const aiBooked = { ...appointment, id: '12', created_via: 'ai' };
const conversation42 = {
  name: 'inbox_conversation',
  params: { accountId: '1', conversation_id: 42 },
};

const mountGrid = (appointments, column = {}) =>
  mount(AgendaGrid, {
    props: {
      columns: [{ key: '25', label: 'Dra. Ana', appointments, ...column }],
    },
    global: { mocks: { $t: key => key }, stubs: { RouterLink } },
  });

describe('AgendaGrid', () => {
  it('emits the appointment clicked', async () => {
    const wrapper = mountGrid([appointment]);

    await wrapper.find('[role="button"]').trigger('click');

    expect(wrapper.emitted('select')).toEqual([[appointment]]);
  });

  it('shows the Auris badge, linked to the conversation, only on what the AI booked', async () => {
    const wrapper = mountGrid([appointment, booked]);
    const links = wrapper.findAllComponents(RouterLink);

    expect(links).toHaveLength(1);
    expect(links[0].props('to')).toEqual(conversation42);
    expect(links[0].text()).toBe('AGENDA.AURIS.BADGE');

    await links[0].trigger('click');
    expect(wrapper.emitted('select')).toBeUndefined();
  });

  it('shows the Auris badge, without a link, on what the AI booked in the Agenda with no conversation', () => {
    const wrapper = mountGrid([aiBooked]);

    expect(wrapper.findAllComponents(RouterLink)).toHaveLength(0);
    expect(wrapper.find('[role="button"] span.bg-n-brand').text()).toBe(
      'AGENDA.AURIS.BADGE'
    );
  });

  it('highlights today and dims the past', () => {
    const today = mountGrid([appointment], { today: true });
    expect(today.find('span.bg-n-brand').text()).toBe('Dra. Ana');
    expect(today.find('.bg-n-slate-2').exists()).toBe(false);

    const past = mountGrid([appointment], { past: true });
    expect(past.find('span.bg-n-brand').exists()).toBe(false);
    expect(past.find('.bg-n-slate-2').exists()).toBe(true);
    expect(past.find('[role="button"]').classes()).toContain('opacity-60');
  });
});

describe('AppointmentDialog', () => {
  const mountDialog = item => {
    const wrapper = mount(AppointmentDialog, {
      props: { locale: 'pt-BR' },
      global: {
        stubs: {
          RouterLink,
          Dialog: { template: '<div><slot /></div>', methods: { open() {} } },
        },
      },
    });
    wrapper.vm.open(item);
    return wrapper.vm.$nextTick().then(() => wrapper);
  };

  it('shows the basic data of the appointment, with a dash for what the ERP lacks', async () => {
    const wrapper = await mountDialog(appointment);
    const text = wrapper.text();

    expect(text).toContain('Maria Souza');
    expect(text).toContain('Dra. Ana');
    expect(text).toContain('AGENDA.STATUS.CONFIRMED');
    expect(text).toContain('AGENDA.APPOINTMENT.PROCEDURE—');
    expect(text).not.toContain('AGENDA.AURIS.BOOKED');
  });

  it('opens the patient conversation of an appointment the AI booked', async () => {
    const wrapper = await mountDialog(booked);

    expect(wrapper.text()).toContain('AGENDA.AURIS.BOOKED');
    expect(wrapper.findComponent(RouterLink).props('to')).toEqual(
      conversation42
    );
  });

  it('marks an AI booking with no conversation as booked by Auris, without the link', async () => {
    const wrapper = await mountDialog(aiBooked);

    expect(wrapper.text()).toContain('AGENDA.AURIS.BOOKED');
    expect(wrapper.findComponent(RouterLink).exists()).toBe(false);
  });
});
