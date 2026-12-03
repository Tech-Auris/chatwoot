import { mount } from '@vue/test-utils';
import { nextTick } from 'vue';
import WebhookForm from '../WebhookForm.vue';
import { isHttpsUrl, isValidJsonBody } from '../shared/validators';
import { buildStore, lastEmitted } from './helpers';

const FLOW = {
  id: 1,
  draft_graph: {
    nodes: [{ id: 'n_q', type: 'question', data: { name: 'Nome' } }],
  },
};

const mountForm = modelValue =>
  mount(WebhookForm, {
    props: { modelValue, node: { id: 'n_hook', type: 'webhook' }, flow: FLOW },
    global: { plugins: [buildStore()] },
  });

const secretHeader = {
  id: 'h1',
  key: 'Authorization',
  value: '••••',
  secret: true,
};

const valueInput = wrapper =>
  wrapper.find('input[data-test="webhook-header-value"]');

describe('WebhookForm', () => {
  describe('URL', () => {
    it('flags an address that is not https', async () => {
      const wrapper = mountForm({ url: 'http://api.clinica.com' });

      expect(wrapper.text()).toContain(
        'Use an address that starts with https://'
      );

      await wrapper
        .find('input[data-test="webhook-url"]')
        .setValue('https://api.clinica.com/{{contact.phone_number}}');
      await nextTick();

      expect(wrapper.text()).not.toContain(
        'Use an address that starts with https://'
      );
      expect(lastEmitted(wrapper).url).toBe(
        'https://api.clinica.com/{{contact.phone_number}}'
      );
    });

    it('checks the scheme only', () => {
      expect(isHttpsUrl('https://n8n.clinica.com/webhook/x')).toBe(true);
      expect(isHttpsUrl('HTTPS://n8n.clinica.com')).toBe(true);
      expect(isHttpsUrl('http://n8n.clinica.com')).toBe(false);
      expect(isHttpsUrl('ftp://n8n.clinica.com')).toBe(false);
      expect(isHttpsUrl('')).toBe(false);
    });
  });

  describe('secret headers', () => {
    it('shows a saved secret masked, as a password, without its value', () => {
      const wrapper = mountForm({ headers: [secretHeader] });

      const input = valueInput(wrapper);
      expect(input.element.value).toBe('');
      expect(input.attributes('type')).toBe('password');
      expect(input.attributes('placeholder')).toContain('saved');
    });

    it('keeps the mask when another field changes', async () => {
      const wrapper = mountForm({ url: '', headers: [secretHeader] });

      await wrapper
        .find('input[data-test="webhook-url"]')
        .setValue('https://x.com');
      await nextTick();

      expect(lastEmitted(wrapper).headers[0]).toEqual(secretHeader);
    });

    it('sends the new value when the secret is edited', async () => {
      const wrapper = mountForm({ headers: [secretHeader] });

      await valueInput(wrapper).setValue('Bearer novo');
      await nextTick();

      expect(lastEmitted(wrapper).headers[0]).toMatchObject({
        value: 'Bearer novo',
        secret: true,
      });
    });

    it('clears the mask when the header stops being secret', async () => {
      const wrapper = mountForm({ headers: [secretHeader] });

      await wrapper
        .find('[data-test="webhook-header-secret"]')
        .trigger('click');
      await nextTick();

      expect(lastEmitted(wrapper).headers[0]).toMatchObject({
        value: '',
        secret: false,
      });
      expect(valueInput(wrapper).attributes('type')).toBe('text');
    });
  });

  describe('JSON body', () => {
    it('accepts Liquid tokens inside and outside strings', () => {
      expect(isValidJsonBody('')).toBe(true);
      expect(isValidJsonBody('{"nome": "{{contact.name}}"}')).toBe(true);
      expect(isValidJsonBody('{"id": {{conversation.display_id}}}')).toBe(true);
      expect(isValidJsonBody('{"nome": ')).toBe(false);
    });

    it('shows whether the body is valid', async () => {
      const wrapper = mountForm({ method: 'POST', body: '{"a": 1' });
      const status = () => wrapper.find('[data-test="webhook-body-status"]');

      expect(status().text()).toBe('Invalid JSON');

      await wrapper.setProps({
        modelValue: { method: 'POST', body: '{"a": 1}' },
      });
      await nextTick();

      expect(status().text()).toBe('Valid JSON');
    });

    it('fills the template with contact, conversation and flow answers', async () => {
      const wrapper = mountForm({ method: 'POST', body: '' });

      await wrapper
        .find('[data-test="webhook-insert-template"]')
        .trigger('click');
      await nextTick();

      const body = JSON.parse(lastEmitted(wrapper).body);
      expect(body.contact.name).toBe('{{contact.name}}');
      expect(body.conversation.id).toBe('{{conversation.display_id}}');
      expect(body.answers).toEqual({ Nome: '{{flow.answers.n_q}}' });
    });
  });
});
