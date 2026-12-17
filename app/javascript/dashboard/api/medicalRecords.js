/* global axios */
import ApiClient from './ApiClient';

// Prontuário eletrônico for the reception: which patients have finalized
// entries, by whom and when (never the clinical content).
class MedicalRecordsAPI extends ApiClient {
  constructor() {
    super('medical_records', { accountScoped: true });
  }

  // q, page, patient_id
  list(params) {
    return axios.get(this.url, { params });
  }
}

export default new MedicalRecordsAPI();
