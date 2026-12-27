require "test_helper"

class Api::V1::MeControllerTest < ActionDispatch::IntegrationTest
  test "identifies the user and token" do
    token = create_token(%w[ read ])
    get api_v1_me_path, headers: bearer(token)

    assert_response :success
    assert_equal users(:one).id, response.parsed_body["id"]
    assert_equal %w[ read ], response.parsed_body.dig("token", "scopes")
    assert token.reload.last_used_at
  end

  test "rejects a missing, unknown or revoked token" do
    revoked = create_token(%w[ read ]).tap(&:revoke!)

    [ {}, { "Authorization" => "Bearer nope" }, bearer(revoked) ].each do |headers|
      get api_v1_me_path, headers: headers
      assert_response :unauthorized
      assert_equal "unauthorized", response.parsed_body.dig("error", "code")
    end
  end

  test "rejects a token without the needed scope" do
    get api_v1_me_path, headers: bearer(create_token(%w[ programs:write ]))

    assert_response :forbidden
  end

  test "a browser session does not open the API" do
    sign_in_as users(:one)
    get api_v1_me_path

    assert_response :unauthorized
  end

  test "changes the time zone, but not for agents" do
    assert_equal "Europe/Helsinki", api(:patch, "/me", { time_zone: "Europe/Helsinki" })["time_zone"]

    api(:patch, "/me", { time_zone: "Mars/Olympus" })
    assert_response :unprocessable_content
    api(:patch, "/me", { email_address: "x@example.com" })
    assert_response :unprocessable_content
    api(:patch, "/me", { time_zone: "UTC" }, token: api_token("agent"))
    assert_response :forbidden
  end

  private
    def create_token(scopes)
      users(:one).api_tokens.create!(name: "Test", scopes:)
    end

    def bearer(token)
      { "Authorization" => "Bearer #{token.plaintext}" }
    end
end
