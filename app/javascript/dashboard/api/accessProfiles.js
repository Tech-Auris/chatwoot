/* global axios */
import ApiClient from './ApiClient';

class AccessProfilesAPI extends ApiClient {
  constructor() {
    super('access_profiles', { accountScoped: true });
  }

  catalog() {
    return axios.get(`${this.url}/catalog`);
  }
}

export default new AccessProfilesAPI();
