class Program < ApplicationRecord
  include SoftDeletable

  MAX_WEEKS = 52

  belongs_to :user
  has_many :planned_workouts, -> { kept.order(:week, :day, :position) }
  soft_deletes :planned_workouts

  scope :with_workouts, -> { includes(planned_workouts: [ :workouts, { planned_sets: :exercise } ]) }

  validates :name, presence: true
  validates :weeks, numericality: { only_integer: true, in: 1..MAX_WEEKS }, allow_nil: true
  validates :active, inclusion: { in: [ true, false ] }
  validates :active, uniqueness: { scope: :user_id, conditions: -> { kept }, message: "program already exists" },
    if: -> { active? && !deleted? }

  def next_workout
    planned_workouts.where.missing(:workouts).first
  end

  # Workouts skipped in earlier weeks do not hold up the calendar.
  def first_to_do
    planned_workouts.find { |workout| !workout.done? && workout.week.to_i >= current_week.to_i }
  end

  def workouts_in_week_of(date)
    week = starts_on ? (date.beginning_of_week - starts_on.beginning_of_week).to_i / 7 + 1 : next_workout&.week
    planned_workouts.where(week:)
  end

  def next_position
    (planned_workouts.maximum(:position) || -1) + 1
  end

  def deactivate_others
    user.programs.where(active: true).where.not(id:).find_each { |other| other.update!(active: false) }
  end

  # Programs written through the API have no number of weeks, only workouts with any week.
  def week_count
    [ weeks, last_planned_week, 1 ].compact.max.clamp(..MAX_WEEKS)
  end

  def last_planned_week
    planned_workouts.filter_map(&:week).max
  end

  def current_week
    week = (Date.current - starts_on.beginning_of_week).to_i.div(7) + 1 if starts_on
    week if week&.between?(1, week_count)
  end

  def add_week!
    transaction do
      last = week_count
      update!(weeks: last + 1)
      copy_week(last, to: last + 1)
    end
  end

  def fill_empty_weeks!
    transaction do
      last = last_planned_week
      (last + 1..week_count).each { |week| copy_week(last, to: week) } if last
    end
  end

  def remove_week!(week)
    return unless week.between?(1, week_count)

    transaction do
      remaining = week_count - 1
      planned_workouts.where(week:).each(&:soft_delete!)
      planned_workouts.where(week: week + 1..).each { |workout| workout.update!(week: workout.week - 1) }
      update!(weeks: remaining.clamp(1, MAX_WEEKS))
    end
  end

  private
    def copy_week(week, to:)
      planned_workouts.where(week:).each { |workout| workout.copy_to!(week: to, day: workout.day) }
    end
end
