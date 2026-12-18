/* global axios */
import ApiClient from './ApiClient';

// Propostas (Padrão plan): the clinic's proposals for its patients.
class QuotesAPI extends ApiClient {
  constructor() {
    super('quotes', { accountScoped: true });
  }

  // status, patient_id, contact_id, q, page
  list(params) {
    return axios.get(this.url, { params });
  }

  // { clinic_unit_id, clinic_procedure_id, professional_id } → { state, amount_cents }
  suggestedPrice(params) {
    return axios.get(`${this.url}/suggested_price`, { params });
  }

  // { conversation_id } posts the link in the conversation; { copy_link: true } only marks it sent.
  send(id, data = {}) {
    return axios.post(`${this.url}/${id}/send`, data);
  }

  // approve, reject, mark_financing, execute
  act(id, action) {
    return axios.post(`${this.url}/${id}/${action}`);
  }
}

export default new QuotesAPI();
