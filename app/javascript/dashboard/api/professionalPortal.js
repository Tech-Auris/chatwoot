/* global axios */
import ApiClient from './ApiClient';

// The professional login's own screens: Minha agenda (one day) and Meus
// pacientes (read only). The status actions and blocks go through NativeAgendaAPI.
class ProfessionalPortalAPI extends ApiClient {
  constructor() {
    super('my_patients', { accountScoped: true });
  }

  // date: yyyy-MM-dd
  agenda(date) {
    return axios.get(`${this.baseUrl()}/my_agenda`, { params: { date } });
  }

  // q, page
  patients(params) {
    return axios.get(this.url, { params });
  }
}

export default new ProfessionalPortalAPI();
