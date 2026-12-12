import { mount } from '@vue/test-utils';
import { nextTick } from 'vue';
import Draggable from 'vuedraggable';
import MenuForm from '../MenuForm.vue';
import { buildStore, lastEmitted } from './helpers';

const option = (id, title) => ({ id, title, aliases: [] });

const mountForm = modelValue =>
  mount(MenuForm, {
    props: {
      modelValue,
      node: { id: 'n_menu', type: 'menu' },
      flow: { id: 1 },
    },
    global: { plugins: [buildStore()] },
  });

const addButton = wrapper => wrapper.find('[data-test="menu-add-option"]');

describe('MenuForm', () => {
  it('fills the contract defaults without emitting on mount', () => {
    const wrapper = mountForm({ content: 'Olá' });

    expect(wrapper.findAll('[data-test="menu-option"]')).toHaveLength(1);
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
  });

  it('adds an option with a new id and emits the whole data', async () => {
    const wrapper = mountForm({
      content: 'Como podemos ajudar?',
      options: [option('a', 'Agendar consulta')],
      interactive_type: 'button',
    });

    await addButton(wrapper).trigger('click');
    await nextTick();

    const data = lastEmitted(wrapper);
    expect(data.content).toBe('Como podemos ajudar?');
    expect(data.options).toHaveLength(2);
    expect(data.options[0]).toEqual(option('a', 'Agendar consulta'));
    expect(data.options[1].id).toBeTruthy();
    expect(data.options[1].id).not.toBe('a');
    expect(data.list_button_text).toBe('See options');
    expect(data.footer).toBe('Reply with the option number.');
    expect(data.no_reply_minutes).toBe(30);
  });

  it('keeps buttons to 3 options', async () => {
    const wrapper = mountForm({
      options: [option('a', 'Um'), option('b', 'Dois'), option('c', 'Três')],
      interactive_type: 'button',
    });

    expect(addButton(wrapper).attributes('disabled')).toBeDefined();
    await addButton(wrapper).trigger('click');
    await nextTick();

    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
    expect(wrapper.text()).toContain(
      'Buttons allow up to 3 options. Use List for more.'
    );
  });

  it('lets a list grow past 3 options and locks the button format then', async () => {
    const wrapper = mountForm({
      options: [option('a', 'Um'), option('b', 'Dois'), option('c', 'Três')],
      interactive_type: 'list',
    });

    expect(addButton(wrapper).attributes('disabled')).toBeUndefined();
    await addButton(wrapper).trigger('click');
    await nextTick();

    expect(lastEmitted(wrapper).options).toHaveLength(4);
    expect(
      wrapper.find('[data-test="choice-button"]').attributes('disabled')
    ).toBeDefined();
  });

  it('emits the new order when the options are dragged', async () => {
    const wrapper = mountForm({
      options: [option('a', 'Um'), option('b', 'Dois'), option('c', 'Três')],
      interactive_type: 'button',
    });

    const draggable = wrapper.findComponent(Draggable);
    const [first, second, third] = draggable.props('modelValue');
    draggable.vm.$emit('update:modelValue', [third, first, second]);
    await nextTick();

    expect(lastEmitted(wrapper).options.map(item => item.id)).toEqual([
      'c',
      'a',
      'b',
    ]);
  });

  it('removes an option but always keeps one', async () => {
    const wrapper = mountForm({
      options: [option('a', 'Um'), option('b', 'Dois')],
    });

    await wrapper
      .findAll('[data-test="menu-option-remove"]')[0]
      .trigger('click');
    await nextTick();

    expect(lastEmitted(wrapper).options.map(item => item.id)).toEqual(['b']);
    expect(
      wrapper.find('[data-test="menu-option-remove"]').attributes('disabled')
    ).toBeDefined();
  });

  it('flags a title too long for buttons', () => {
    const wrapper = mountForm({
      options: [option('a', 'Agendar uma consulta já')],
      interactive_type: 'button',
    });

    expect(wrapper.text()).toContain('Up to 20 characters in this format.');
  });

  it('previews buttons for the official API and numbered text elsewhere', async () => {
    const wrapper = mountForm({
      content: 'Escolha:',
      options: [option('a', 'Agendar consulta'), option('b', 'Valores')],
      interactive_type: 'button',
      footer: 'Responda com o número da opção.',
    });

    expect(wrapper.findAll('[data-test="preview-button"]')).toHaveLength(2);
    const numbered = wrapper.find('[data-test="preview-numbered"]').text();
    expect(numbered).toContain('1 - Agendar consulta');
    expect(numbered).toContain('2 - Valores');
    expect(numbered).toContain('Responda com o número da opção.');

    await wrapper.find('[data-test="choice-list"]').trigger('click');

    expect(wrapper.find('[data-test="preview-list-button"]').exists()).toBe(
      true
    );
    expect(lastEmitted(wrapper).interactive_type).toBe('list');
  });

  it('replaces its copy when another node is opened, without emitting', async () => {
    const wrapper = mountForm({ options: [option('a', 'Um')] });

    await wrapper.setProps({
      modelValue: { options: [option('x', 'X'), option('y', 'Y')] },
    });
    await nextTick();

    expect(wrapper.findAll('[data-test="menu-option"]')).toHaveLength(2);
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
  });
});
