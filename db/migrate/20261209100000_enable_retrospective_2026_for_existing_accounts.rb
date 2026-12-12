# Retrospectiva 2026 is on for every account (features.yml already turns it on
# for new ones); the flag stays per account so it can be switched off in Super Admin.
#
# Plain SQL on purpose: this migration runs before the ones that add the billing
# columns, and loading Account here fails because its enums point at them.
class EnableRetrospective2026ForExistingAccounts < ActiveRecord::Migration[7.1]
  FEATURE = :feature_retrospective_2026

  def up
    column, flags = Featurable::FEATURES_BY_COLUMN.find { |_column, mapping| mapping.value?(FEATURE) }
    bit = 1 << (flags.key(FEATURE) - 1)
    execute("UPDATE accounts SET #{column} = #{column} | #{bit}")
  end

  def down; end
end
