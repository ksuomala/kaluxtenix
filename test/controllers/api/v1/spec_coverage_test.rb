require "test_helper"

class Api::V1::SpecCoverageTest < ActionDispatch::IntegrationTest
  test "the spec is valid and lists exactly the routes that exist" do
    routes = Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s.delete_suffix("(.:format)")
      "#{route.verb} #{path.delete_prefix(ApiTestHelper::PREFIX).gsub(/:(\w+)/, '{\1}')}" if path.start_with?(ApiTestHelper::PREFIX)
    end
    documented = ApiTestHelper::SPEC["paths"].flat_map do |path, item|
      item.keys.excluding("parameters").map { |verb| "#{verb.upcase} #{path}" }
    end

    assert JSONSchemer.openapi(ApiTestHelper::SPEC).valid?
    assert_equal routes.sort, documented.sort
  end
end
