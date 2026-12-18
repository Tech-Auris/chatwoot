# A line of a clinic invoice: a procedure of an attended appointment, a proposal item or a
# description typed by hand. A discount is a negative line.
class ClinicInvoiceItem < ApplicationRecord
  belongs_to :clinic_invoice
  belongs_to :appointment_procedure, optional: true

  validates :description, presence: true
end
