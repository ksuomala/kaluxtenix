class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_path, alert: "Too many attempts. Try again in a few minutes." }

  def new
  end

  def create
    if user = User.authenticate_by(params.permit(:email_address, :password))
      user.adopt_time_zone(params[:time_zone])
      start_new_session_for user
      redirect_to after_authentication_url
    else
      flash.now[:alert] = "Wrong email address or password."
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path, status: :see_other
  end
end
