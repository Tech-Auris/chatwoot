/* global axios */
import ApiClient from './ApiClient';

// Settings → Minha assinatura: the plan, token usage, pending items and the
// self-service upgrade.
class SubscriptionAPI extends ApiClient {
  constructor() {
    super('subscription', { accountScoped: true });
  }

  show() {
    return axios.get(this.url);
  }

  catalog() {
    return axios.get(`${this.url}/catalog`);
  }

  // `payload`: { kind, items: [{ price_id, quantity }] }
  preview(payload) {
    return axios.post(`${this.url}/preview`, payload);
  }

  // `payload`: { kind, items, payment_method, installments }
  createOrder(payload) {
    return axios.post(`${this.url}/orders`, payload);
  }

  order(orderId) {
    return axios.get(`${this.url}/orders/${orderId}`);
  }

  // A Stripe page to save the card the AI tokens are charged on.
  tokenCard() {
    return axios.post(`${this.url}/token_card`);
  }
}

export default new SubscriptionAPI();
