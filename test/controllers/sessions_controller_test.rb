require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = User.take }

  test "new" do
    get new_session_path
    assert_response :success
  end

  test "create with valid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_redirected_to root_path
    assert cookies[:session_id]
  end

  test "create with invalid credentials keeps the email address" do
    post session_path, params: { email_address: @user.email_address, password: "wrong" }

    assert_response :unprocessable_content
    assert_select "input[name=email_address][value=?]", @user.email_address
    assert_nil cookies[:session_id]
  end

  test "destroy" do
    sign_in_as(User.take)

    delete session_path

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id]
  end

  test "create stores the browser's time zone" do
    post session_path, params: { email_address: @user.email_address, password: "password", time_zone: "Europe/Helsinki" }

    assert_equal "Europe/Helsinki", @user.reload.time_zone
  end

  test "a JSON request without a session gets 401 instead of a redirect" do
    post exercises_path, params: { name: "Row" }, as: :json

    assert_response :unauthorized
  end

  test "signing in returns to the page that asked for it, but not to a form's address" do
    get weight_path
    post session_path, params: { email_address: @user.email_address, password: "password" }
    assert_redirected_to weight_path

    delete session_path
    post workouts_path
    post session_path, params: { email_address: @user.email_address, password: "password" }
    assert_redirected_to root_path
  end
end
