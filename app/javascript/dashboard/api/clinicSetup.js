/* global axios */
import ApiClient from './ApiClient';

// The clinic's guided setup (Api::V1::Accounts::ClinicSetupsController): the prefill, the
// Clínica block, the catalog of blocks 3–5 (Convênios, Procedimentos, Profissionais) and the
// completion stamp. Units are saved through ClinicUnitsAPI.
class ClinicSetupAPI extends ApiClient {
  constructor() {
    super('clinic_setup', { accountScoped: true });
  }

  show() {
    return axios.get(this.url);
  }

  update(clinic) {
    return axios.patch(this.url, clinic);
  }

  catalog() {
    return axios.get(`${this.url}/catalog`);
  }

  updateInsurers(payload) {
    return axios.put(`${this.url}/insurers`, payload);
  }

  updateProcedures(payload) {
    return axios.put(`${this.url}/procedures`, payload);
  }

  saveProfessional(payload) {
    return axios.post(`${this.url}/professionals`, payload);
  }

  complete() {
    return axios.post(`${this.url}/complete`);
  }
}

export default new ClinicSetupAPI();
