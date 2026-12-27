class Api::V1::DocumentsController < Api::V1::BaseController
  def show
    render_record existing_record
  end

  def create
    record = write { save(new_record) }
    render_record record, status: :created
  end

  def update
    created = false
    record = write do
      created = request.put? && !records.exists?(id: params[:id])
      save(created ? new_record(id: params[:id]) : existing_record)
    end
    render_record record, status: created ? :created : :ok
  end

  def destroy
    write { records.find(params[:id]).soft_delete! }
    head :no_content
  end

  private
    def records
      model.where(user: current_user)
    end

    def new_record(id: nil)
      model.new(id:, user: current_user)
    end

    def existing_record
      records.find(params[:id]).tap { |record| raise Gone if record.deleted? }
    end

    def save(record)
      write_document(record)
    end
end
