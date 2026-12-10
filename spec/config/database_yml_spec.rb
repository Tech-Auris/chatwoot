require 'rails_helper'

RSpec.describe 'config/database.yml' do # rubocop:disable RSpec/DescribeClass
  def rendered_config
    YAML.safe_load(ERB.new(Rails.root.join('config/database.yml').read).result, aliases: true)['production']
  end

  it 'keeps the Rails defaults when the variables are not set' do
    with_modified_env(DB_POOL_IDLE_TIMEOUT: nil, DB_PREPARED_STATEMENTS: nil) do
      expect(rendered_config).to include('idle_timeout' => 300, 'prepared_statements' => true)
    end
  end

  it 'reads the idle timeout and disables prepared statements from the environment' do
    with_modified_env(DB_POOL_IDLE_TIMEOUT: '60', DB_PREPARED_STATEMENTS: 'false') do
      expect(rendered_config).to include('idle_timeout' => 60, 'prepared_statements' => false)
    end
  end
end
