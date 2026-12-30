class Api::V1::ProgramsController < Api::V1::DocumentsController
  self.write_scope = "programs:write"

  def index
    render json: { data: records.kept.order(active: :desc, updated_at: :desc).map { |program| ApiSerializer.program_summary(program) } }
  end

  private
    def model = Program

    def save(program)
      program.deactivate_others if ActiveModel::Type::Boolean.new.cast(document["active"])
      super
    end
end
