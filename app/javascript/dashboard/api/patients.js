/* global axios */
import ApiClient from './ApiClient';

class PatientsAPI extends ApiClient {
  constructor() {
    super('patients', { accountScoped: true });
  }

  // Prontuário → Pacientes: q, health_insurance, link, birthday_month, sort, page, per_page.
  list(params) {
    return axios.get(this.url, { params });
  }

  forContact(contactId) {
    return axios.get(this.url, {
      params: { contact_id: contactId, per_page: 100 },
    });
  }
}

export default new PatientsAPI();
