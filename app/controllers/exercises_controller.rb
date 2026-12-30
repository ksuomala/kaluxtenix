class ExercisesController < ApplicationController
  include VersionedSaves

  def create
    exercise = write do
      # The browser picks the id, so repeating a request whose response got lost does not fail on the taken name.
      record = Exercise.find_or_initialize_by(user: Current.user, id: params[:id])
      write_document(record, params.permit(:name, :tracking_type, :primary_muscle))
    end
    render json: ApiSerializer.exercise(exercise), status: :created
  end

  def update
    save_version(Exercise.where(user: Current.user), params[:id]) { |exercise| write_document(exercise, params.permit(:notes)) }
  end
end
