import { mount } from '@vue/test-utils';
import StickyNode from '../StickyNode.vue';
import { FLOW_EDITOR_CONTEXT } from '../../context';

vi.mock('@vue-flow/node-resizer', () => ({
  NodeResizeControl: {
    name: 'NodeResizeControl',
    props: {
      nodeId: String,
      position: String,
      variant: String,
      keepAspectRatio: Boolean,
    },
    template: '<div class="resize-control" />',
  },
}));

const DATA = { content: 'Lembrete', color: 'amber', width: 260, height: 180 };

const mountNote = ({ selected = true, noteActions } = {}) =>
  mount(StickyNode, {
    props: { id: 'n_note', data: DATA, selected },
    global: {
      provide: { [FLOW_EDITOR_CONTEXT]: { noteActions } },
      directives: {
        dompurifyHtml: (el, { value }) => {
          el.innerHTML = value;
        },
      },
    },
  });

describe('StickyNode', () => {
  it('shows delete, colors, the four sides and four proportional corners when selected', async () => {
    const noteActions = { update: vi.fn(), resize: vi.fn(), remove: vi.fn() };
    const wrapper = mountNote({ noteActions });
    const controls = wrapper.findAllComponents({ name: 'NodeResizeControl' });

    expect(controls.filter(c => c.props('variant') === 'line')).toHaveLength(4);
    // Without it the control renders but never resizes.
    expect(controls.every(c => c.props('nodeId') === 'n_note')).toBe(true);
    const corners = controls.filter(c => c.props('variant') !== 'line');
    expect(corners).toHaveLength(4);
    expect(corners.every(c => c.props('keepAspectRatio'))).toBe(true);

    await wrapper.find('button[title="Delete note"]').trigger('click');
    expect(noteActions.remove).toHaveBeenCalledWith('n_note');

    await wrapper.find('button[title="Blue"]').trigger('click');
    expect(noteActions.update).toHaveBeenCalledWith('n_note', {
      ...DATA,
      color: 'blue',
    });
  });

  it('is read-only without note actions (Executions tab)', () => {
    const wrapper = mountNote();
    expect(wrapper.text()).toContain('Lembrete');
    expect(
      wrapper.findAllComponents({ name: 'NodeResizeControl' })
    ).toHaveLength(0);
    expect(wrapper.find('button').exists()).toBe(false);
  });
});
