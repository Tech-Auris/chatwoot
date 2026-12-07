# One recurring line of a customer's subscription: the plan or an add-on, at
# its list price for the cycle (`unit_amount`, in cents) and how many of it.
# == Schema Information
#
# Table name: account_subscription_items
#
#  id                      :bigint           not null, primary key
#  kind                    :string           default("plan"), not null
#  name                    :string           not null
#  quantity                :integer          default(1), not null
#  unit_amount             :integer          default(0), not null
#  created_at              :datetime         not null
#  updated_at              :datetime         not null
#  account_subscription_id :bigint           not null
#  stripe_price_id         :string
#  stripe_product_id       :string
#
# Indexes
#
#  index_account_subscription_items_on_account_subscription_id  (account_subscription_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_subscription_id => account_subscriptions.id)
#
class AccountSubscriptionItem < ApplicationRecord
  belongs_to :account_subscription

  validates :name, presence: true
  validates :quantity, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
