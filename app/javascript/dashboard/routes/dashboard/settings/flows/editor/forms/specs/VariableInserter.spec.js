import { mount } from '@vue/test-utils';
import VariableInserter from '../shared/VariableInserter.vue';
import { buildStore } from './helpers';

const FLOW = {
  id: 1,
  draft_graph: {
    nodes: [
      { id: 'start', type: 'start', data: {} },
      { id: 'n_q', type: 'question', data: { name: 'Nome do paciente' } },
      { id: 'n_m', type: 'menu', data: { name: 'Menu inicial' } },
      { id: 'n_x', type: 'message', data: { name: 'Boas-vindas' } },
    ],
  },
};

const mountInserter = (props = {}) =>
  mount(VariableInserter, {
    props: { flow: FLOW, ...props },
    global: { plugins: [buildStore()] },
  });

const open = async wrapper => {
  await wrapper.find('[data-test="variable-inserter-toggle"]').trigger('click');
};

const itemLabels = wrapper =>
  wrapper.findAll('button').map(button => button.text().trim());

describe('VariableInserter', () => {
  it('offers the account variables as vars tokens', async () => {
    const wrapper = mount(VariableInserter, {
      props: { flow: FLOW },
      global: {
        plugins: [buildStore({ variables: [{ id: 1, key: 'link_agenda' }] })],
      },
    });
    await open(wrapper);

    await wrapper
      .findAll('button')
      .find(item => item.text().trim() === 'link_agenda')
      .trigger('click');

    expect(wrapper.emitted('insert')[0]).toEqual(['{{vars.link_agenda}}']);
  });

  it('stays closed until the button is clicked', async () => {
    const wrapper = mountInserter();
    expect(itemLabels(wrapper)).not.toContain('First name');

    await open(wrapper);

    expect(itemLabels(wrapper)).toContain('First name');
  });

  it('lists the contact and conversation custom attributes', async () => {
    const wrapper = mountInserter();
    await open(wrapper);

    expect(itemLabels(wrapper)).toEqual(
      expect.arrayContaining(['Convênio', 'Procedimento', 'Clinic name'])
    );
  });

  it('emits the Liquid token of the variable picked and closes', async () => {
    const wrapper = mountInserter();
    await open(wrapper);

    const button = wrapper
      .findAll('button')
      .find(item => item.text().trim() === 'Convênio');
    await button.trigger('click');

    expect(wrapper.emitted('insert')[0]).toEqual([
      '{{contact.custom_attribute.convenio}}',
    ]);
    expect(itemLabels(wrapper)).not.toContain('Convênio');
  });

  it('offers ready-made functions (dates, hashing)', async () => {
    const wrapper = mountInserter();
    await open(wrapper);

    const button = wrapper
      .findAll('button')
      .find(item => item.text().trim() === 'Hashed phone (SHA-256)');
    await button.trigger('click');

    expect(wrapper.emitted('insert')[0]).toEqual([
      '{{ contact.phone_number | digits | sha256 }}',
    ]);
  });

  it('emits the conversation attribute token with its prefix', async () => {
    const wrapper = mountInserter();
    await open(wrapper);

    const button = wrapper
      .findAll('button')
      .find(item => item.text().trim() === 'Procedimento');
    await button.trigger('click');

    expect(wrapper.emitted('insert')[0]).toEqual([
      '{{conversation.custom_attribute.procedimento}}',
    ]);
  });

  it('hides the flow answers unless asked for', async () => {
    const wrapper = mountInserter();
    await open(wrapper);

    expect(itemLabels(wrapper)).not.toContain('Nome do paciente');
  });

  it('lists question and menu answers of the flow, except the current node', async () => {
    const wrapper = mountInserter({
      includeFlowAnswers: true,
      node: { id: 'n_m', type: 'menu' },
    });
    await open(wrapper);

    const labels = itemLabels(wrapper);
    expect(labels).toContain('Nome do paciente');
    expect(labels).not.toContain('Menu inicial');
    expect(labels).not.toContain('Boas-vindas');

    const button = wrapper
      .findAll('button')
      .find(item => item.text().trim() === 'Nome do paciente');
    await button.trigger('click');
    expect(wrapper.emitted('insert')[0]).toEqual(['{{flow.answers.n_q}}']);
  });
});
