class Api::V1::PlannedWorkoutsController < Api::V1::BaseController
  self.write_scope = "programs:write"

  def show
    render_record planned_workout
  end

  def create
    workout = write do
      program = Program.kept.where(user: current_user).find(params[:program_id])
      position = (program.planned_workouts.maximum(:position) || -1) + 1
      write_document(program.planned_workouts.new(position:))
    end
    render_record workout, status: :created
  end

  def update
    render_record(write { write_document(planned_workout) })
  end

  def destroy
    write { planned_workouts.find(params[:id]).soft_delete! }
    head :no_content
  end

  private
    def planned_workouts
      PlannedWorkout.where(program: Program.where(user: current_user))
    end

    def planned_workout
      planned_workouts.find(params[:id]).tap { |workout| raise Gone if workout.deleted? }
    end
end
