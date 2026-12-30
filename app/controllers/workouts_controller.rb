class WorkoutsController < ApplicationController
  include VersionedSaves

  before_action :no_store, only: :show

  def show
    @workout = Current.user.workouts.includes(workout_sets: :exercise).find(params[:id])

    respond_to do |format|
      format.html
      format.json { render json: WorkoutLog.new(@workout) }
    end
  end

  def create
    planned_workout = Current.user.planned_workouts.find(params[:planned_workout_id]) if params[:planned_workout_id].present?

    workout = write do
      Current.user.workouts.in_progress.first || planned_workout&.start_workout! ||
        Current.user.workouts.create!(name: "Workout", started_at: Time.current)
    end

    # A repeated tap finds the workout it already started, which needs no explanation.
    if workout.planned_workout != planned_workout
      redirect_to workout, alert: "Finish or discard this workout before you start another one."
    else
      redirect_to workout
    end
  end

  def update
    save_version(Current.user.workouts, params[:id]) do |workout|
      finishing = workout.finished_at.nil?
      write_document(workout, params.permit(:finished_at, :notes))
      workout.remove_unfinished_sets if finishing && workout.finished_at?
    end
  end

  def destroy
    save_version(Current.user.workouts, params[:id], &:soft_delete!)
  end
end
