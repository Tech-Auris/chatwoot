require 'rails_helper'

RSpec.describe Pricing::ResolveService do
  let(:unit) { create(:clinic_unit, insurance_acceptance: 'listed') }
  let(:link) { create(:professional_unit, clinic_unit: unit, professional: create(:professional, account: unit.account)) }
  let(:procedure) { create(:clinic_procedure, clinic_unit: unit, price_state: 'amount', base_price_cents: 30_000) }
  let(:insurer) { create(:clinic_insurer, clinic_unit: unit) }
  let(:plan) { create(:clinic_insurance_plan, clinic_insurer: insurer) }

  def resolve(**payer)
    described_class.new(professional_unit: link, procedure: procedure, **payer).perform
  end

  it "uses the professional's private line, or else the procedure's base price" do
    expect(resolve).to eq(state: 'amount', amount_cents: 30_000, notes: nil)

    link.prices.create!(clinic_procedure: procedure, price_state: 'amount', amount_cents: 40_000)
    expect(resolve[:amount_cents]).to eq(40_000)
  end

  it "uses the plan's line, then the insurer's line, and is not covered without one" do
    expect(resolve(insurer: insurer)[:state]).to eq('not_covered')

    link.prices.create!(clinic_procedure: procedure, clinic_insurer: insurer, price_state: 'covered')
    expect(resolve(insurer: insurer, plan: plan)[:state]).to eq('covered')

    link.prices.create!(clinic_procedure: procedure, clinic_insurer: insurer, clinic_insurance_plan: plan, price_state: 'copay', amount_cents: 5_000)
    expect(resolve(insurer: insurer, plan: plan)).to include(state: 'copay', amount_cents: 5_000)
  end

  it 'is not covered for an insurer the professional excludes or a plan the unit excludes' do
    link.prices.create!(clinic_procedure: procedure, clinic_insurer: insurer, price_state: 'covered')
    plan.update!(excluded: true, exclusion_reason: 'Rede restrita')
    expect(resolve(insurer: insurer, plan: plan)[:state]).to eq('not_covered')

    link.replace_insurer_rules!([{ clinic_insurer_id: insurer.id, excluded: true, exclusion_reason: 'Não credenciado' }])
    expect(resolve(insurer: insurer)[:state]).to eq('not_covered')
  end

  context 'when the insurer covers every procedure of the unit' do
    before { insurer.update!(procedures_scope: 'all') }

    it 'covers a procedure with no line, a new one included, and not the exclusions' do
      expect(resolve(insurer: insurer, plan: plan)).to eq(state: 'covered', amount_cents: nil, notes: nil)
      expect(described_class.new(professional_unit: link, procedure: create(:clinic_procedure, clinic_unit: unit), insurer: insurer).perform[:state])
        .to eq('covered')

      insurer.procedure_exclusions.create!(clinic_procedure: procedure)
      expect(resolve(insurer: insurer.reload)[:state]).to eq('not_covered')
    end

    it 'still lets a specific line win over the rule and its exclusions' do
      insurer.procedure_exclusions.create!(clinic_procedure: procedure)
      link.prices.create!(clinic_procedure: procedure, clinic_insurer: insurer, price_state: 'copay', amount_cents: 5_000)

      expect(resolve(insurer: insurer.reload)).to include(state: 'copay', amount_cents: 5_000)
    end

    it 'is not covered for a professional who does not take the insurer or an excluded plan' do
      plan.update!(excluded: true, exclusion_reason: 'Rede restrita')
      expect(resolve(insurer: insurer, plan: plan)[:state]).to eq('not_covered')

      link.replace_insurer_rules!([{ clinic_insurer_id: insurer.id, excluded: true, exclusion_reason: 'Não credenciado' }])
      expect(resolve(insurer: insurer)[:state]).to eq('not_covered')
    end
  end

  it 'refuses a price line for an insurer the professional does not take or a procedure of another unit' do
    link.update!(insurers_scope: 'listed')

    expect(link.prices.build(clinic_procedure: procedure, clinic_insurer: insurer, price_state: 'covered')).not_to be_valid
    expect(link.prices.build(clinic_procedure: create(:clinic_procedure), price_state: 'free')).not_to be_valid
    expect(link.prices.build(clinic_procedure: procedure, price_state: 'covered')).not_to be_valid
  end
end
