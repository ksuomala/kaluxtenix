class Api::V1::MeController < Api::V1::BaseController
  self.write_scope = "profile:write"

  def show
    render_me
  end

  def update
    write { write_document(current_user) }
    render_me
  end

  private
    def render_me
      render json: ApiSerializer.user(current_user).merge(token: { name: current_token.name, scopes: current_token.scopes })
    end
end
