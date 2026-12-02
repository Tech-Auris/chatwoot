import { describe, it, expect, vi } from 'vitest';
import { flushPromises, mount } from '@vue/test-utils';
import { defineComponent, h } from 'vue';
import AvatarEditor from '../components/AvatarEditor.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: {
    listAssets: () =>
      Promise.resolve({
        data: {
          paths: [
            '8_pessoas/pessoa_03.png',
            '9_avatar/Body_32x32_01.png',
            '9_avatar/Eyes_32x32_01.png',
            '9_avatar/Outfit_01_32x32_01.png',
            '9_avatar/Hairstyle_01_32x32_01.png',
          ],
        },
      }),
  },
}));
vi.mock('../composables/useAvatarArt', () => ({
  IDLE_FRONT: {},
  drawLook: () => Promise.resolve(null),
  loadArt: () => Promise.resolve(null),
  useAvatarArt: () => ({ thumbnail: () => '', swatch: () => '' }),
}));

// Stubs keep what they get as attrs.
const DialogStub = defineComponent({
  emits: ['close'],
  setup(_, { slots, emit, expose }) {
    expose({ open: () => {}, close: () => emit('close') });
    return () => h('div', slots.default?.());
  },
});
const TabBarStub = defineComponent({ setup: () => () => h('div') });
const ButtonStub = defineComponent({
  setup:
    (_, { attrs }) =>
    () =>
      h('button', { 'data-icon': attrs.icon }),
});

const mountEditor = async props => {
  const wrapper = mount(AvatarEditor, {
    props: { title: 'Avatar', ...props },
    global: {
      stubs: { Dialog: DialogStub, TabBar: TabBarStub, Button: ButtonStub },
    },
  });
  await flushPromises();
  return wrapper;
};
const dialogOf = wrapper => wrapper.findComponent(DialogStub);
const dialogAttr = (wrapper, name) => dialogOf(wrapper).vm.$attrs[name];
const stepButtons = wrapper => wrapper.findAll('nav button:not([data-icon])');
const pick = async (wrapper, step) => {
  await stepButtons(wrapper)[step].trigger('click');
  const option = wrapper
    .findAll('.grid button')
    .find(button => !button.attributes('title'));
  await option.trigger('click');
};

describe('AvatarEditor', () => {
  it('asks for skin, eyes and outfit on the first visit, without closing', async () => {
    const wrapper = await mountEditor({ avatar: {}, required: true });
    expect(dialogAttr(wrapper, 'disable-confirm-button')).toBe(true);
    expect(dialogAttr(wrapper, 'dismissable')).toBe(false);
    expect(dialogAttr(wrapper, 'show-cancel-button')).toBe(false);
    expect(stepButtons(wrapper).map(b => b.text())).toEqual([
      '1 VIRTUAL_CLINIC.AVATAR.PARTS.BODY',
      '2 VIRTUAL_CLINIC.AVATAR.PARTS.EYES',
      '3 VIRTUAL_CLINIC.AVATAR.PARTS.HAIR VIRTUAL_CLINIC.AVATAR.OPTIONAL',
      '4 VIRTUAL_CLINIC.AVATAR.PARTS.OUTFIT',
      '5 VIRTUAL_CLINIC.AVATAR.PARTS.ACCESSORY VIRTUAL_CLINIC.AVATAR.OPTIONAL',
    ]);

    await pick(wrapper, 0);
    await pick(wrapper, 1);
    expect(dialogAttr(wrapper, 'disable-confirm-button')).toBe(true);
    await pick(wrapper, 3);
    expect(dialogAttr(wrapper, 'disable-confirm-button')).toBe(false);

    await dialogOf(wrapper).vm.$emit('confirm');
    expect(wrapper.emitted('save')[0][0]).toEqual({
      body: 'Body_32x32_01',
      eyes: 'Eyes_32x32_01',
      outfit: 'Outfit_01_32x32_01',
    });
  });

  it('takes a premade character from its own tab, without the steps', async () => {
    const wrapper = await mountEditor({ avatar: {}, required: true });
    await wrapper.findComponent(TabBarStub).vm.$emit('tabChanged', {
      key: 'premade',
    });
    expect(wrapper.find('nav').exists()).toBe(false);

    await wrapper.find('.grid button').trigger('click');
    expect(dialogAttr(wrapper, 'disable-confirm-button')).toBe(false);
    await dialogOf(wrapper).vm.$emit('confirm');
    expect(wrapper.emitted('save')[0][0]).toEqual({
      sheet: '8_pessoas/pessoa_03.png',
    });
  });

  it('starts over from the empty figure after a premade one', async () => {
    const wrapper = await mountEditor({ avatar: {}, required: true });
    const tabBar = wrapper.findComponent(TabBarStub);
    await tabBar.vm.$emit('tabChanged', { key: 'premade' });
    await wrapper.find('.grid button').trigger('click');
    await tabBar.vm.$emit('tabChanged', { key: 'build' });
    expect(wrapper.findAll('nav .i-lucide-check').length).toBe(4);

    await wrapper.find('[data-icon="i-lucide-rotate-ccw"]').trigger('click');
    expect(wrapper.findAll('nav .i-lucide-check').length).toBe(0);
    expect(dialogAttr(wrapper, 'disable-confirm-button')).toBe(true);
    expect(
      wrapper.find('[data-icon="i-lucide-rotate-ccw"]').attributes('disabled')
    ).toBeDefined();
  });

  it('opens on the premade tab for someone wearing one', async () => {
    const wrapper = await mountEditor({
      avatar: { sheet: '8_pessoas/pessoa_03.png' },
    });
    expect(
      wrapper.findComponent(TabBarStub).vm.$attrs['initial-active-tab']
    ).toBe(1);
    expect(dialogAttr(wrapper, 'dismissable')).toBe(true);
  });
});
