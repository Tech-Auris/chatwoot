/* global axios */
import ApiClient from './ApiClient';

// GET /clinic_readiness: the "Prontidão da Auris" of the clinic (Clinic::Readiness on the server).
class ClinicReadinessAPI extends ApiClient {
  constructor() {
    super('clinic_readiness', { accountScoped: true });
  }

  show() {
    return axios.get(this.url);
  }
}

export default new ClinicReadinessAPI();
