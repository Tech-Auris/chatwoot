import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import ptBR from 'dashboard/i18n/locale/pt_BR/clinicFieldHelp.json';
import en from 'dashboard/i18n/locale/en/clinicFieldHelp.json';
import FieldHelp from '../FieldHelp.vue';
import { FIELD_HELP_KEYS } from '../fieldHelpKeys';

vi.mock('dashboard/composables/store', async () => {
  const { ref } = await import('vue');
  return {
    useMapGetter: name =>
      name === 'getCurrentAccountId'
        ? ref(1)
        : ref(() => ({ name: 'Clínica Sorriso' })),
  };
});

// jsdom has <dialog> but not its modal methods.
HTMLDialogElement.prototype.showModal = function showModal() {
  this.open = true;
};
HTMLDialogElement.prototype.close = function close() {
  this.open = false;
};

let wrapper;
const mountHelp = props => {
  wrapper = mount(FieldHelp, {
    props,
    attachTo: document.body,
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'pt_BR',
          messages: { pt_BR: ptBR },
        }),
      ],
    },
  });
};
const dialog = () => document.querySelector('dialog');
const triggers = () => wrapper.findAll('button[aria-label]');

afterEach(() => {
  wrapper?.unmount();
  document.body.innerHTML = '';
});

describe('FieldHelp', () => {
  it('renders the two labelled icons next to the field', () => {
    mountHelp({ helpKey: FIELD_HELP_KEYS.UNIT.NAME });

    expect(triggers().map(button => button.attributes('aria-label'))).toEqual([
      'O que preencher em Nome da unidade',
      'Como a Auris usa Nome da unidade',
    ]);
    expect(dialog().open).toBe(false);
  });

  it('opens on the "what to fill in" tab with the examples', async () => {
    mountHelp({ helpKey: 'UNIT.NAME' });

    await triggers()[0].trigger('click');

    expect(dialog().open).toBe(true);
    expect(dialog().textContent).toContain('Nome da unidade');
    expect(dialog().textContent).toContain('Exemplos');
    // {clinic} takes the account name.
    expect(dialog().textContent).toContain('Clínica Sorriso Barra');
    expect(
      dialog().querySelector('[role="tab"][aria-selected="true"]').textContent
    ).toContain('O que preencher');
  });

  it('opens on the Auris tab with bold text and the sample conversation', async () => {
    mountHelp({ helpKey: 'SETUP.UNIT_NAME' });

    await triggers()[1].trigger('click');

    expect(dialog().querySelector('strong').textContent).toBe(
      'pergunta em qual o paciente prefere'
    );
    expect(dialog().textContent).toContain('Na conversa');
    expect(dialog().textContent).toContain('Quero marcar uma consulta.');
  });

  it('switches tabs inside the dialog', async () => {
    mountHelp({ helpKey: 'UNIT.NAME' });
    await triggers()[0].trigger('click');

    dialog().querySelectorAll('[role="tab"]')[1].click();
    await flushPromises();

    expect(dialog().textContent).toContain('Na conversa');
  });

  it('closes on Esc and on the close button', async () => {
    mountHelp({ helpKey: 'UNIT.NAME' });
    await triggers()[0].trigger('click');

    // The browser closes a modal <dialog> on Esc and fires `close`.
    dialog().close();
    dialog().dispatchEvent(new Event('close'));
    await flushPromises();
    expect(dialog().open).toBe(false);
    expect(dialog().textContent).not.toContain('Exemplos');

    await triggers()[0].trigger('click');
    [...dialog().querySelectorAll('button')]
      .find(button => button.textContent.includes('Fechar'))
      .click();
    await flushPromises();
    expect(dialog().open).toBe(false);
  });

  it('hides the Auris icon and tab when the field has no effect on the chat', async () => {
    mountHelp({ helpKey: 'UNIT.NAME', withoutAuris: true });

    expect(triggers()).toHaveLength(1);
    await triggers()[0].trigger('click');
    expect(dialog().querySelectorAll('[role="tab"]')).toHaveLength(1);
  });
});

describe('clinic field help catalog', () => {
  const keys = Object.values(FIELD_HELP_KEYS).flatMap(area =>
    Object.values(area)
  );
  const entry = (messages, key) =>
    key
      .split('.')
      .reduce((node, part) => node[part], messages.CLINIC_FIELD_HELP);

  it('has the 84 entries in both languages with the same shape', () => {
    expect(keys).toHaveLength(84);
    keys.forEach(key => {
      const pt = entry(ptBR, key);
      const english = entry(en, key);
      expect(Object.keys(english).sort()).toEqual(Object.keys(pt).sort());
      expect(english.EXAMPLES?.length).toBe(pt.EXAMPLES?.length);
    });
  });
});
