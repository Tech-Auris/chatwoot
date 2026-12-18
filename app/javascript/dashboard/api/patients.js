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

  // Prontuário Auris (Padrão plan): merges two patients into the one with the oldest record.
  merge(id, otherId) {
    return axios.post(`${this.url}/${id}/merge`, { other_id: otherId });
  }

  // The patient's insurance cards; `meta.insurers` lists the clinic's insurers and plans.
  insurances(id) {
    return axios.get(`${this.url}/${id}/insurances`);
  }

  saveInsurance(id, { id: insuranceId, ...data }) {
    const url = `${this.url}/${id}/insurances`;
    return insuranceId
      ? axios.patch(`${url}/${insuranceId}`, data)
      : axios.post(url, data);
  }

  deleteInsurance(id, insuranceId) {
    return axios.delete(`${this.url}/${id}/insurances/${insuranceId}`);
  }

  forContact(contactId) {
    return axios.get(this.url, {
      params: { contact_id: contactId, per_page: 100 },
    });
  }
}

export default new PatientsAPI();
