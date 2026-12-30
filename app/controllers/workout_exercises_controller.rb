class WorkoutExercisesController < ApplicationController
  def show
    workout = Current.user.workouts.find(params[:workout_id])
    exercise = Current.user.exercises.find(params[:id])
    render json: WorkoutLog.new(workout, exercises: [ exercise ]).exercises_as_json[exercise.id]
  end
end
