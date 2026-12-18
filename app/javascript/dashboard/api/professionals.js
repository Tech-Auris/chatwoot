/* global axios */
import ApiClient from './ApiClient';

class ProfessionalsAPI extends ApiClient {
  constructor() {
    super('professionals', { accountScoped: true });
  }

  getForUnit(unitId) {
    return axios.get(this.url, { params: { clinic_unit_id: unitId } });
  }

  getAll() {
    return axios.get(this.url);
  }

  prices(id, unitId) {
    return axios.get(`${this.url}/${id}/prices`, {
      params: { clinic_unit_id: unitId },
    });
  }

  // The professional's login (Acesso tab): invite by e-mail, or remove it.
  grantAccess(id, email) {
    return axios.post(`${this.url}/${id}/access`, { email });
  }

  // Whether the professional reads every patient's medical record (else only the ones they saw).
  setMedicalRecordScope(id, seesAll) {
    return axios.patch(`${this.url}/${id}/access`, {
      sees_all_medical_records: seesAll,
    });
  }

  revokeAccess(id) {
    return axios.delete(`${this.url}/${id}/access`);
  }

  savePrice(id, unitId, { id: priceId, ...data }) {
    const url = `${this.url}/${id}/prices`;
    const params = { clinic_unit_id: unitId };
    return priceId
      ? axios.patch(`${url}/${priceId}`, data, { params })
      : axios.post(url, data, { params });
  }
}

export default new ProfessionalsAPI();
