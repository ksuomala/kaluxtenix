class WeightController < ApplicationController
  EARLIEST_DAY = Date.new(2000)

  before_action :set_date

  def show
    load_page
  end

  def update
    @typed = params[:weight_kg].to_s

    if weight_kg = BodyWeight.typed_kg(@typed)
      write { write_document(BodyWeight.entry_for(Current.user, @date), "weight_kg" => weight_kg) }
      redirect_to weight_path, notice: (day_notice("Saved #{helpers.weight_text(weight_kg)} kg for") unless @date.today?)
    else
      load_page
      render :show, status: :unprocessable_content
    end
  end

  def destroy
    write { BodyWeight.on(Current.user, @date).first!.soft_delete! }
    redirect_to weight_path, notice: day_notice("Deleted the weight for"), status: :see_other
  end

  private
    # Without a date the day is decided when the form arrives, so a page left open overnight cannot change yesterday.
    def set_date
      @chosen = params[:date].present?
      @date = @chosen ? Date.iso8601(params[:date].to_s) : Date.current
      raise Date::Error unless @date.between?(EARLIEST_DAY, Date.current)
    rescue Date::Error
      redirect_to weight_path, alert: "Choose a day that is not in the future.", status: :see_other
    end

    def load_page
      @entry = Current.user.body_weights.find_by(measured_on: @date)
      @latest = Current.user.body_weights.where(measured_on: ..@date).order(:measured_on).last
      @trend = BodyWeightTrend.new(Current.user, from: Date.current - 27, to: Date.current)
    end

    def day_notice(text)
      "#{text} #{helpers.weight_day(@date)}."
    end
end
