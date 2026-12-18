/* global axios */
import ApiClient from './ApiClient';

// The clinic's guided setup (Api::V1::Accounts::ClinicSetupsController): the prefill, the
// Clínica block and the completion stamp. Units are saved through ClinicUnitsAPI.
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

  complete() {
    return axios.post(`${this.url}/complete`);
  }
}

export default new ClinicSetupAPI();
