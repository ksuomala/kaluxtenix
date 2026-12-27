require "test_helper"

class ApiTokenTest < ActiveSupport::TestCase
  setup do
    @token = users(:one).api_tokens.create!(name: "Claude", scopes: ApiToken::PRESETS["agent"])
  end

  test "authenticates by plaintext and stores only the digest" do
    assert_equal @token, ApiToken.authenticate(@token.plaintext)
    assert_not_includes @token.reload.attributes.values, @token.plaintext
    assert_nil ApiToken.authenticate(@token.token_digest)
    assert_nil ApiToken.authenticate(nil)
  end

  test "a revoked token stops working" do
    @token.revoke!

    assert_nil ApiToken.authenticate(@token.plaintext)
  end

  test "agents can write programs but not workouts" do
    assert @token.allows?("programs:write")
    assert_not @token.allows?("workouts:write")
  end

  test "rejects unknown scopes" do
    assert_not users(:one).api_tokens.build(name: "x", scopes: %w[ admin ]).valid?
  end
end
