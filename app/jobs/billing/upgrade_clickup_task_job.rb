# Every paid upgrade opens a task on the commercial team's "Upgrade" list in
# ClickUp (Super Admin → Settings → Commercial), so somebody follows it up.
class Billing::UpgradeClickupTaskJob < ApplicationJob
  queue_as :default

  LIST_CONFIG = 'COMMERCIAL_UPGRADE_CLICKUP_LIST_ID'.freeze

  def perform(order_id)
    order = UpgradeOrder.find(order_id)
    return if order.clickup_task_id.present? || list_id.blank?

    client = Integrations::Clickup::Client.new
    return unless client.configured?

    task = client.create_task(list_id: list_id, name: "Upgrade · #{order.account.name}", description: description(order))
    order.update!(clickup_task_id: task['id'])
  end

  private

  def list_id
    @list_id ||= GlobalConfigService.load(LIST_CONFIG, '').to_s.strip
  end

  def description(order)
    [
      "Cliente: #{order.account.name} (conta #{order.account_id})",
      "Itens: #{order.summary}",
      "Tipo: #{order.kind_recurring? ? 'recorrente, até a renovação' : 'avulso'}",
      "Valor: #{format_money(order.charge_amount)}",
      "Forma de pagamento: #{order.payment_label}",
      ("Contratado por: #{order.user.name} (#{order.user.email})" if order.user)
    ].compact.join("\n")
  end

  def format_money(cents)
    ActiveSupport::NumberHelper.number_to_currency(cents / 100.0, unit: 'R$ ', separator: ',', delimiter: '.')
  end
end
