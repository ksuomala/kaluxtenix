class PlannedWorkoutsController < ApplicationController
  wrap_parameters false

  def show
    @program = Current.user.programs.with_workouts.find(planned_workout.program_id)
    @planned_workout = @program.planned_workouts.find { |workout| workout.id == planned_workout.id }
    render "programs/show"
  end

  def new
    @program = Current.user.programs.with_workouts.find(params[:program_id])
    @planned_workout = PlannedWorkout.new(params.permit(:week, :day).merge(id: SecureRandom.uuid_v7, program: @program))
    render "programs/show"
  end

  def create
    workout = write do
      program = Current.user.programs.find(params[:program_id])
      # The page picks the id, so saving again after a lost response does not add the workout twice.
      record = program.planned_workouts.find_or_initialize_by(id: params[:id])
      record.position = program.next_position if record.new_record?
      write_document(record, document)
    end
    show_saved workout, status: :created
  end

  def update
    saved = write do
      if params[:version] == helpers.version_of(planned_workout) && !planned_workout.done?
        planned_workout.position = planned_workout.program.next_position if moving?
        write_document(planned_workout, document)
      end
    end
    saved ? show_saved(saved) : head(:conflict)
  end

  def copy
    target = { day: params[:day], replace: params[:replace] == "true" }

    if params[:week] == "later"
      write { planned_workout.copy_to_later_weeks!(**target) }
      redirect_to planned_workout
    else
      redirect_to write { planned_workout.copy_to!(week: params[:week], **target) }
    end
  end

  def destroy
    write { planned_workout.soft_delete! }
    redirect_to program_path(planned_workout.program_id, week: planned_workout.week), status: :see_other
  end

  private
    def planned_workout
      @found ||= Current.user.planned_workouts.find(params[:id])
    end

    def show_saved(workout, status: :ok)
      render json: { version: helpers.version_of(workout.reload) }, status:, location: planned_workout_path(workout)
    end

    def moving?
      document.slice("week", "day").any? { |field, value| planned_workout[field] != value }
    end

    def document
      request.request_parameters.to_h.except("id", "version")
    end
end
