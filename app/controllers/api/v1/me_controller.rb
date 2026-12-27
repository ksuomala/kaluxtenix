class Api::V1::MeController < Api::V1::BaseController
  requires_scope "read"

  def show
    render json: {
      id: current_user.id,
      email_address: current_user.email_address,
      token: { name: current_token.name, scopes: current_token.scopes }
    }
  end
end
