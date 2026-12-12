/* global axios */
import ApiClient from './ApiClient';

class RetrospectiveAPI extends ApiClient {
  constructor() {
    super('retrospective', { accountScoped: true });
  }

  get(year) {
    return axios.get(this.url, { params: { year } });
  }
}

export default new RetrospectiveAPI();
