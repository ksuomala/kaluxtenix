class WorkoutSetsController < ApplicationController
  include VersionedSaves

  rescue_from ActiveModel::RangeError do
    render json: { error: { message: "A number is too large", details: [ { path: "", message: "A number is too large" } ] } },
      status: :unprocessable_content
  end

  def update
    save_version(Current.user.workouts, params[:workout_id]) do |workout|
      set = WorkoutSet.where(workout:).find_or_initialize_by(id: params[:id])
      placed = set.persisted? && !set.deleted?
      set.deleted_at = nil
      set.position ||= workout.workout_sets.count
      write_document(set, changes_to(set))
      workout.place_set(set, params.permit(order: [])[:order].to_a) unless placed
    end
  end

  def destroy
    save_version(Current.user.workouts, params[:workout_id]) { |workout| workout.workout_sets.find_by(id: params[:id])&.soft_delete! }
  end

  private
    # The browser sends the whole set, in case it is new here, and names what the user changed. The rest can be out of date.
    def changes_to(set)
      attributes = params.expect(set: DocumentWriter::FIELDS.fetch("WorkoutSet"))
      changed = params.permit(changed: [])[:changed]
      changed && set.persisted? ? attributes.slice(*changed) : attributes
    end
end
