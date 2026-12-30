class LogController < ApplicationController
  before_action :no_store

  def show
    if (@workout = Current.user.workouts.in_progress.includes(workout_sets: :exercise).first)
      render "workouts/show"
    else
      @program = Current.user.programs.find_by(active: true)
      @next_workout = @program&.next_workout
      @workouts_this_week = @program&.workouts_in_week_of(Date.current)&.includes(:workouts).to_a - [ @next_workout ]
      @recent_workouts = Current.user.workouts.includes(workout_sets: :exercise).order(started_at: :desc).limit(5)
    end
  end
end
