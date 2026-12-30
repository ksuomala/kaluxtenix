class ProgramsController < ApplicationController
  before_action :set_program, only: %i[ edit update destroy ]

  def index
    @programs = Current.user.programs.includes(:planned_workouts).order(active: :desc, updated_at: :desc)
  end

  def show
    @program = Current.user.programs.with_workouts.find(params[:id])
    @week = params[:week].to_i.clamp(1, @program.week_count) if params[:week]
    @planned_workout = @program.first_to_do unless @week
  end

  def new
    @program = Program.new(starts_on: Date.current.next_week, weeks: 4)
  end

  def create
    @program = Program.new(user: Current.user)
    write do
      @program.active = Current.user.programs.where(active: true).none?
      save(%i[ name starts_on weeks ])
    end
    redirect_to @program
  rescue DocumentWriter::Invalid => error
    show_errors error, :new
  end

  def edit
  end

  def update
    write do
      @program.deactivate_others if params.dig(:program, :active) == "true"
      save(%i[ name starts_on active ])
    end
    redirect_to @program, status: :see_other
  rescue DocumentWriter::Invalid => error
    show_errors error, :edit
  end

  def destroy
    write { @program.soft_delete! }
    redirect_to programs_path, status: :see_other
  end

  private
    def set_program
      @program = Current.user.programs.find(params[:id])
    end

    def save(fields)
      attributes = params.expect(program: fields).transform_values(&:presence).to_h
      # The number of weeks is not in the API document, so DocumentWriter only validates and saves it.
      @program.weeks = attributes.delete("weeks") if attributes.key?("weeks")
      write_document(@program, attributes)
    end

    def show_errors(error, template)
      @problems = error.details.to_h { |detail| [ detail[:path], detail[:message] ] }
      render template, status: :unprocessable_content
    end
end
