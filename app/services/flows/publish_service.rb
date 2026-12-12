# Freezes the draft into a new immutable version after validating it. A test
# version ("Testar" in the editor) skips nothing but is never the flow's
# published version and doesn't take a version number of its own.
class Flows::PublishService
  Result = Struct.new(:version, :errors, :warnings, keyword_init: true) do
    def success? = version.present?
  end

  def initialize(flow, user: nil, test: false)
    @flow = flow
    @user = user
    @test = test
  end

  def perform
    validator = Flows::GraphValidator.new(@flow)
    return Result.new(errors: validator.errors, warnings: validator.warnings) if validator.errors.any?

    version = Flow.transaction do
      created = @flow.versions.create!(number: next_number, graph: @flow.draft_graph, trigger: @flow.trigger, settings: @flow.settings,
                                       test: @test, published_by: @user, published_at: Time.current)
      @flow.update!(published_version: created, updated_by: @user || @flow.updated_by) unless @test
      created
    end
    Result.new(version: version, errors: [], warnings: validator.warnings)
  end

  private

  def next_number
    published = @flow.versions.where(test: false).maximum(:number).to_i
    @test ? published : published + 1
  end
end
