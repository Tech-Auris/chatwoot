/* global axios */
import ApiClient from './ApiClient';

// The electronic medical record of the professional login: a patient's entries
// (with the templates to start one), drafts, finalizing and addenda.
class ClinicalRecordsAPI extends ApiClient {
  constructor() {
    super('clinical_records', { accountScoped: true });
  }

  list(patientId) {
    return axios.get(this.url, { params: { patient_id: patientId } });
  }

  // data: { answers, text, diagnoses }
  save(id, data) {
    return axios.patch(`${this.url}/${id}`, { data });
  }

  finalize(id) {
    return axios.post(`${this.url}/${id}/finalize`);
  }

  addendum(id, content) {
    return axios.post(`${this.url}/${id}/addendum`, { content });
  }
}

export default new ClinicalRecordsAPI();
