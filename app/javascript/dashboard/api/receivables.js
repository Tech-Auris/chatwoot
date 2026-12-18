/* global axios */
import ApiClient from './ApiClient';

// Financeiro › Contas a receber (Padrão plan).
class ReceivablesAPI extends ApiClient {
  constructor() {
    super('receivables', { accountScoped: true });
  }

  // month (YYYY-MM), clinic_unit_id, payer_kind, status, patient_id
  list(params) {
    return axios.get(this.url, { params });
  }

  showInvoice(id) {
    return axios.get(`${this.url}/invoices/${id}`);
  }

  cancelInvoice(id, reason) {
    return axios.post(`${this.url}/invoices/${id}/cancel`, { reason });
  }

  // { amount_cents, payment_method, card_brand, paid_on, notes }
  registerPayment(installmentId, data) {
    return axios.post(
      `${this.url}/installments/${installmentId}/payments`,
      data
    );
  }

  cancelPayment(id, reason) {
    return axios.post(`${this.url}/payments/${id}/cancel`, { reason });
  }
}

export default new ReceivablesAPI();
