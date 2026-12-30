require "test_helper"

class PasswordsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = User.take }

  test "new" do
    get new_password_path
    assert_response :success
  end

  test "create" do
    post passwords_path, params: { email_address: @user.email_address }
    assert_enqueued_email_with PasswordsMailer, :reset, args: [ @user ]
    assert_redirected_to new_session_path

    follow_redirect!
    assert_notice "reset instructions are on their way"
  end

  test "create for an unknown user redirects but sends no mail" do
    post passwords_path, params: { email_address: "missing-user@example.com" }
    assert_enqueued_emails 0
    assert_redirected_to new_session_path

    follow_redirect!
    assert_notice "reset instructions are on their way"
  end

  test "edit" do
    get edit_password_path(@user.password_reset_token)
    assert_response :success
  end

  test "edit with invalid password reset token" do
    get edit_password_path("invalid token")
    assert_redirected_to new_password_path

    follow_redirect!
    assert_notice "reset link is invalid"
  end

  test "update" do
    assert_changes -> { @user.reload.password_digest } do
      put password_path(@user.password_reset_token), params: { password: "new password", password_confirmation: "new password" }
      assert_redirected_to new_session_path
    end

    follow_redirect!
    assert_notice "Password saved"
  end

  test "update with non matching passwords" do
    token = @user.password_reset_token
    assert_no_changes -> { @user.reload.password_digest } do
      put password_path(token), params: { password: "new password", password_confirmation: "other password" }
      assert_redirected_to edit_password_path(token)
    end

    follow_redirect!
    assert_notice "Repeated password does not match."
  end

  test "update with a short password" do
    token = @user.password_reset_token
    assert_no_changes -> { @user.reload.password_digest } do
      put password_path(token), params: { password: "short", password_confirmation: "short" }
    end

    follow_redirect!
    assert_notice "Password is too short"
  end

  test "update signs out every session" do
    @user.sessions.create!
    put password_path(@user.password_reset_token), params: { password: "new password", password_confirmation: "new password" }

    assert_empty @user.sessions.reload
  end

  private
    def assert_notice(text)
      assert_select "div", /#{text}/
    end
end
