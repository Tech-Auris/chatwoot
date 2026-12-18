import { flushPromises, mount } from '@vue/test-utils';
import { nextTick } from 'vue';
import FlowsAPI from 'dashboard/api/flows';
import AutomationActionInput from 'dashboard/components/widgets/AutomationActionInput.vue';
import AutomationFileInput from 'dashboard/components/widgets/AutomationFileInput.vue';
import WootMessageEditor from 'dashboard/components/widgets/WootWriter/Editor.vue';
import CrmActionForm from '../CrmActionForm.vue';
import { lastEmitted } from './helpers';
import { buildFlowStore } from './storeFixtures';

vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: '1' } }),
}));
vi.mock('dashboard/api/flows', () => ({
  default: { uploadAttachment: vi.fn() },
}));

const FLOW = { id: 3, trigger: { type: 'manual' }, settings: {} };

const mountForm = async actions => {
  const wrapper = mount(CrmActionForm, {
    props: {
      modelValue: { name: 'Ações', actions },
      node: { id: 'n_actions', type: 'crm_action' },
      flow: FLOW,
    },
    global: { plugins: [buildFlowStore()] },
  });
  await flushPromises();
  await nextTick();
  return wrapper;
};

const rowInputs = wrapper => wrapper.findAllComponents(AutomationActionInput);

describe('CrmActionForm', () => {
  it('opens every saved action in the Automations input, emitting nothing', async () => {
    const wrapper = await mountForm([
      { action_name: 'assign_team', action_params: [4] },
      { action_name: 'add_label', action_params: ['vip'] },
      { action_name: 'resolve_conversation', action_params: [] },
      {
        action_name: 'set_custom_attribute',
        action_params: [{ target: 'contact', key: 'convenio', value: 'X' }],
      },
    ]);

    const inputs = rowInputs(wrapper);
    expect(inputs).toHaveLength(4);
    expect(inputs[0].props('modelValue').action_params).toEqual([
      expect.objectContaining({ id: 4, name: 'Recepção' }),
    ]);
    expect(inputs[1].props('modelValue').action_params).toEqual([
      expect.objectContaining({ id: 'vip' }),
    ]);
    expect(inputs[3].props('showActionInput')).toBe(false);
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
  });

  it('saves the actions in the Automations format, with the ids', async () => {
    const wrapper = await mountForm([
      { action_name: 'assign_team', action_params: [4] },
    ]);

    rowInputs(wrapper)[0].vm.$emit('update:modelValue', {
      action_name: 'add_label',
      action_params: [{ id: 'vip', name: 'vip' }],
    });
    await nextTick();

    expect(lastEmitted(wrapper)).toEqual({
      name: 'Ações',
      actions: [{ action_name: 'add_label', action_params: ['vip'] }],
    });
  });

  it('starts "Definir atributo" on the contact and asks for the attribute', async () => {
    const wrapper = await mountForm([
      { action_name: 'add_label', action_params: [] },
    ]);
    const input = rowInputs(wrapper)[0];

    input.vm.$emit('update:modelValue', {
      action_name: 'set_custom_attribute',
      action_params: [],
    });
    input.vm.$emit('resetAction');
    await nextTick();

    expect(lastEmitted(wrapper).actions).toEqual([
      {
        action_name: 'set_custom_attribute',
        action_params: [{ target: 'contact', key: '', value: '' }],
      },
    ]);
    expect(wrapper.text()).toContain('Choose the attribute.');
  });

  it('keeps a migrated "Limpar atributo" with plain keys on the Automations input', async () => {
    const wrapper = await mountForm([
      {
        action_name: 'remove_custom_attribute',
        action_params: ['procedimento'],
      },
      {
        action_name: 'remove_custom_attribute',
        action_params: [{ target: 'contact', key: 'convenio' }],
      },
    ]);
    const [plain, flowRow] = rowInputs(wrapper);

    expect(plain.props('showActionInput')).toBe(true);
    expect(flowRow.props('showActionInput')).toBe(false);
  });

  it('uploads attachments to the flow', async () => {
    FlowsAPI.uploadAttachment.mockResolvedValue({ data: { blob_id: 77 } });
    const wrapper = await mountForm([
      { action_name: 'send_attachment', action_params: [55] },
    ]);
    const fileInput = wrapper.findComponent(AutomationFileInput);
    const file = new File(['x'], 'guia.pdf');

    expect(fileInput.text()).toContain('Successfully Uploaded');
    await expect(fileInput.vm.uploadAttachment(file)).resolves.toBe(77);
    expect(FlowsAPI.uploadAttachment).toHaveBeenCalledWith(3, file);
  });

  describe('"Enviar mensagem privada"', () => {
    const MENTION = '[@Ana](mention://user/7/Ana) pode assumir?';

    it('reopens the saved note with its mentions in a private editor, emitting nothing', async () => {
      const wrapper = await mountForm([
        { action_name: 'add_private_note', action_params: [MENTION] },
      ]);
      const editor = wrapper.findComponent(WootMessageEditor);

      expect(editor.props('isPrivate')).toBe(true);
      expect(editor.props('modelValue')).toBe(MENTION);
      expect(
        rowInputs(wrapper)[0]
          .props('actionTypes')
          .find(action => action.key === 'add_private_note').label
      ).toBe('Send private message');
      expect(wrapper.emitted('update:modelValue')).toBeUndefined();
    });

    it('saves the text with the mentions as the note param', async () => {
      const wrapper = await mountForm([
        { action_name: 'add_private_note', action_params: [] },
      ]);

      wrapper
        .findComponent(WootMessageEditor)
        .vm.$emit('update:modelValue', MENTION);
      await nextTick();

      expect(lastEmitted(wrapper).actions).toEqual([
        { action_name: 'add_private_note', action_params: [MENTION] },
      ]);
    });

    it('asks for the text', async () => {
      const wrapper = await mountForm([
        { action_name: 'add_private_note', action_params: ['  '] },
      ]);

      expect(wrapper.text()).toContain('Write the message.');
    });
  });
});
