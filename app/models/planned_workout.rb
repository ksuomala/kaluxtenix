class PlannedWorkout < ApplicationRecord
  include SoftDeletable

  belongs_to :program, touch: true
  has_many :planned_sets, -> { kept.order(:position) }
  has_many :workouts, -> { kept }
  soft_deletes :planned_sets

  delegate :user, to: :program

  validates :name, presence: true
  validates :week, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :day, numericality: { only_integer: true, in: 1..7 }, allow_nil: true

  # Day 1 is Monday, also when the program starts later in its first week.
  def scheduled_on
    program.starts_on.beginning_of_week + (week - 1).weeks + (day - 1).days if program.starts_on && week && day
  end

  def latest_workout
    workouts.max_by(&:started_at)
  end

  def done?
    latest_workout&.finished_at?
  end

  def later_weeks
    week.to_i + 1..program.week_count
  end

  def copy_to_later_weeks!(day:, replace: false)
    transaction { later_weeks.each { |later| copy_to!(week: later, day:, replace:) } }
  end

  def copy_to!(week:, day:, replace: false)
    transaction do
      program.planned_workouts.where(week:, day:).where.missing(:workouts).where.not(id:).each(&:soft_delete!) if replace

      program.planned_workouts.create!(name:, notes:, week:, day:, position: program.next_position).tap do |copy|
        planned_sets.includes(:exercise).each { |set| copy.planned_sets.create!(set.copyable_attributes) }
      end
    end
  end

  def start_workout!(id: nil, started_at: Time.current)
    transaction do
      user.workouts.create!(id:, planned_workout: self, name:, started_at:).tap do |workout|
        planned_sets.includes(:exercise).each { |set| workout.workout_sets.create!(set.copyable_attributes) }
      end
    end
  end
end
