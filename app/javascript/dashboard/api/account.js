/* global axios */
import ApiClient from './ApiClient';

class AccountAPI extends ApiClient {
  constructor() {
    super('', { accountScoped: true });
  }

  createAccount(data) {
    return axios.post(`${this.apiVersion}/accounts`, data);
  }

  async getCacheKeys() {
    const response = await axios.get(
      `/api/v1/accounts/${this.accountIdFromRoute}/cache_keys`
    );
    return response.data.cache_keys;
  }

  updateMcp(data) {
    return axios.patch(`/api/v1/accounts/${this.accountIdFromRoute}/mcp`, data);
  }

  updateTicketApproval(data) {
    return axios.patch(
      `/api/v1/accounts/${this.accountIdFromRoute}/ticket_approval`,
      data
    );
  }

  enableFeature(feature) {
    return axios.post(
      `/api/v1/accounts/${this.accountIdFromRoute}/enable_feature`,
      { feature }
    );
  }
}

export default new AccountAPI();
