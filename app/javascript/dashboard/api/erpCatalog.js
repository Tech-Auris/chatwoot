/* global axios */
import ApiClient from './ApiClient';

// The items of the clinic's ERP by category (units, insurers, plans, procedures, professionals),
// to link the clinic records to them. Plans take the insurer's code.
class ErpCatalogAPI extends ApiClient {
  constructor() {
    super('erp_catalog', { accountScoped: true });
  }

  search(category, { q, insurerCode, refresh } = {}) {
    return axios.get(`${this.url}/${category}`, {
      params: { q, insurer_code: insurerCode || undefined, refresh },
    });
  }

  // { code: name } for the codes given, null when the ERP doesn't have it.
  resolve(category, codes, insurerCode) {
    return axios.get(`${this.url}/${category}/resolve`, {
      params: { codes, insurer_code: insurerCode || undefined },
    });
  }
}

export default new ErpCatalogAPI();
