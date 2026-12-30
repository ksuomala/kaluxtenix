class WeeksController < ApplicationController
  before_action :set_program

  def create
    write { @program.add_week! }
    open_week @program.week_count
  end

  def fill
    first = write { @program.last_planned_week.to_i.next.tap { @program.fill_empty_weeks! } }
    open_week first
  end

  def destroy
    week = params[:number].to_i
    write { @program.remove_week!(week) }
    redirect_to program_path(@program, week:), status: :see_other
  end

  private
    def set_program
      @program = Current.user.programs.find(params[:program_id])
    end

    # After repeating a week, changing its loads is what comes next.
    def open_week(week)
      redirect_to @program.planned_workouts.where(week:).first || program_path(@program, week:)
    end
end
