import { defineComponent, h } from 'vue';
import { mount } from '@vue/test-utils';
import BlockPanel from '../BlockPanel.vue';

// The side panel and the dialog are native <dialog>s that jsdom can't open: stand-ins render
// their content and record open/close.
const calls = [];
const stub = name =>
  defineComponent({
    name,
    setup(_props, { slots, expose }) {
      expose({
        open: () => calls.push(`${name}:open`),
        close: () => calls.push(`${name}:close`),
      });
      return () =>
        h('div', { 'data-stub': name }, [slots.default?.(), slots.footer?.()]);
    },
  });

const flow = {
  id: 1,
  status: 'draft',
  trigger: {
    type: 'event',
    wait: 'customer_unresponsive',
    event: { event_name: 'message_created', execution_delay: 720 },
  },
  settings: {},
  draft_graph: { nodes: [], edges: [] },
};

const mountPanel = () =>
  mount(BlockPanel, {
    props: { node: { id: 'start', type: 'start', data: {} }, flow },
    global: {
      stubs: {
        SidePanel: stub('SidePanel'),
        Dialog: stub('Dialog'),
        StartForm: true,
      },
    },
  });

describe('BlockPanel', () => {
  beforeEach(() => {
    calls.length = 0;
  });

  it('asks before deleting the gatilho and only then removes it', async () => {
    const wrapper = mountPanel();
    expect(wrapper.text()).toContain('Customer did not reply');

    await wrapper.find('[data-test="remove-trigger"]').trigger('click');
    expect(calls).toContain('Dialog:open');
    expect(wrapper.emitted('removeTrigger')).toBeUndefined();

    wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
    expect(wrapper.emitted('removeTrigger')).toHaveLength(1);
    expect(calls).toContain('SidePanel:close');
  });

  it('still swaps the gatilho from the "+"', async () => {
    const wrapper = mountPanel();
    const change = wrapper
      .findAll('button')
      .find(button => button.text() === 'Change trigger');

    await change.trigger('click');
    expect(wrapper.emitted('changeTrigger')).toHaveLength(1);
  });
});
