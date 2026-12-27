class Api::V1::ProgramsController < Api::V1::DocumentsController
  self.write_scope = "programs:write"

  def index
    render json: { data: records.kept.order(active: :desc, updated_at: :desc).map { |program| ApiSerializer.program_summary(program) } }
  end

  private
    def model = Program

    def save(program)
      if ActiveModel::Type::Boolean.new.cast(document["active"])
        records.kept.where(active: true).where.not(id: program.id).find_each { |active| active.update!(active: false) }
      end
      super
    end
end
