/* global axios */
import ApiClient from './ApiClient';

// Records of one clinic unit: `insurers`, `private_payment_methods` or `price_tables`.
class ClinicUnitRecordsAPI extends ApiClient {
  constructor() {
    super('clinic_units', { accountScoped: true });
  }

  list(unitId, kind) {
    return axios.get(`${this.url}/${unitId}/${kind}`);
  }

  save(unitId, kind, { id, ...data }) {
    return id
      ? axios.patch(`${this.url}/${unitId}/${kind}/${id}`, data)
      : axios.post(`${this.url}/${unitId}/${kind}`, data);
  }
}

export default new ClinicUnitRecordsAPI();
