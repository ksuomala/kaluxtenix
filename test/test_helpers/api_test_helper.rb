module ApiTestHelper
  SPEC = YAML.load_file(Rails.root.join("openapi/v1.yaml"))
  PREFIX = "/api/v1"

  def api(method, path, body = nil, token: api_token)
    public_send(method, "#{PREFIX}#{path}", params: body&.to_json,
      headers: { "Authorization" => "Bearer #{token.plaintext}", "Content-Type" => "application/json" })
    assert_matches_spec(method, path, body)
    response.parsed_body unless response.body.empty?
  end

  def api_token(preset = "full")
    @api_tokens ||= {}
    @api_tokens[preset] ||= users(:one).api_tokens.create!(name: preset, scopes: ApiToken::PRESETS.fetch(preset))
  end

  private
    def assert_matches_spec(method, path, body)
      return assert_valid({ "$ref" => "#/components/schemas/Error" }, response.parsed_body) unless response.successful?

      _, item = SPEC["paths"].sort_by { |template, _| template.count("{") }
        .find { |template, _| path.split("?").first.match?(/\A#{template.gsub(/\{\w+\}/, "[^/]+")}\z/) }
      operation = item&.dig(method.to_s) or flunk "#{method} #{path} is not in the OpenAPI spec"
      documented = operation["responses"][response.status.to_s] or flunk "#{response.status} is not documented for #{method} #{path}"

      assert_valid documented.dig("content", "application/json", "schema"), response.parsed_body if documented["content"]
      assert_valid operation.dig("requestBody", "content", "application/json", "schema"), JSON.parse(body.to_json) if body
    end

    def assert_valid(schema, data)
      errors = JSONSchemer.schema(schema.merge("components" => SPEC["components"]), meta_schema: JSONSchemer.openapi31).validate(data)
      assert_empty errors.map { |error| error["error"] }
    end
end

ActiveSupport.on_load(:action_dispatch_integration_test) do
  include ApiTestHelper
end
