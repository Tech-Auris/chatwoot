/* global axios */
import ApiClient from './ApiClient';

class PatientsAPI extends ApiClient {
  constructor() {
    super('patients', { accountScoped: true });
  }

  forContact(contactId) {
    return axios.get(this.url, { params: { contact_id: contactId } });
  }
}

export default new PatientsAPI();
