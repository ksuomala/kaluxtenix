require "test_helper"

class WeightControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:one) }

  test "saves today's weight, also with a decimal comma" do
    patch weight_path, params: { weight_kg: "80,4" }
    follow_redirect!

    assert_select "p:not([hidden])", "Saved today"
    assert_select "input[name=weight_kg][value='80.4']"
    assert_equal [ Date.current, 80.4 ], users(:one).body_weights.sole.then { |entry| [ entry.measured_on, entry.weight_kg ] }
  end

  test "saving twice keeps one entry" do
    patch weight_path, params: { weight_kg: "80.4" }
    patch weight_path, params: { weight_kg: "80.1" }

    assert_equal 80.1, users(:one).body_weights.sole.weight_kg
  end

  test "keeps what was typed when it is not a weight" do
    [ "", "abc", "0", "804", "80 kg" ].each do |weight_kg|
      patch weight_path, params: { weight_kg: }

      assert_response :unprocessable_content
      assert_select "[role=alert]:not([hidden])", "Enter a weight between 30 and 300 kg, like 80.4."
      assert_select "input[name=weight_kg]" do |(input)|
        assert_equal weight_kg, input["value"]
      end
    end

    assert_empty users(:one).body_weights
  end

  test "the latest weight is only a hint until today's is saved" do
    weigh Date.yesterday, 80.4
    get weight_path

    assert_select "input[name=weight_kg][placeholder='80.4']:not([value])"
    assert_select "p:not([hidden])", /Last weighed/
  end

  test "corrects or adds an earlier day and leaves today alone" do
    weigh Date.current, 80
    weigh Date.current - 3, 81
    get weight_path(date: Date.current - 3)
    assert_select "input[name=weight_kg][value='81.0']"

    patch weight_path, params: { date: Date.current - 3, weight_kg: "80.6" }
    assert_redirected_to weight_path
    assert_match "Saved 80.6 kg for", flash[:notice]
    patch weight_path, params: { date: Date.current - 200, weight_kg: "85" }

    assert_equal [ 85, 80.6, 80 ], users(:one).body_weights.order(:measured_on).pluck(:weight_kg)
  end

  test "deletes a day, which can be saved again" do
    weigh Date.yesterday, 80
    delete weight_path, params: { date: Date.yesterday }
    assert_redirected_to weight_path
    assert_not users(:one).body_weights.exists?

    delete weight_path, params: { date: Date.yesterday }
    assert_redirected_to weight_path

    patch weight_path, params: { date: Date.yesterday, weight_kg: "81" }
    assert_equal 81, users(:one).body_weights.reload.sole.weight_kg
  end

  test "another user's days are neither shown nor deleted" do
    weigh Date.current, 91.7, user: users(:two)
    get weight_path
    assert_no_match "91.7", response.body

    delete weight_path, params: { date: Date.current }
    assert_response :not_found
    assert_equal 1, users(:two).body_weights.count
  end

  test "refuses days in the future and dates that are not dates" do
    [ Date.tomorrow, "0206-01-01", "someday" ].each do |date|
      get weight_path(date:)
      assert_redirected_to weight_path
      patch weight_path, params: { date:, weight_kg: "80" }
      assert_redirected_to weight_path
    end

    assert_empty users(:one).body_weights
  end

  test "today follows the user's time zone" do
    users(:one).update!(time_zone: "Pacific/Auckland")

    travel_to Time.utc(2027, 1, 4, 20) do
      patch weight_path, params: { weight_kg: "80" }
      assert_equal Date.new(2027, 1, 5), users(:one).body_weights.sole.measured_on
    end
  end

  test "shows a message instead of numbers when there is nothing recent" do
    get weight_path
    assert_select "table", false
    assert_match "after the first weight", response.body

    weigh Date.current - 60, 80
    get weight_path
    assert_select "table", false
    assert_match "No weights in the last four weeks.", response.body

    weigh Date.current - 10, 80
    get weight_path
    assert_select "table tbody tr", 1
    assert_match "No weights in 7 days", response.body
  end

  test "lists every day between the first and the last weight" do
    weigh Date.current, 80
    weigh Date.current - 2, 81
    get weight_path

    rows = css_select("table tbody tr").map { |row| row.css("td").map(&:text) }
    assert_equal [ [ "80.0", "80.50" ], [ "–", "–" ], [ "81.0", "81.00" ] ], rows
    assert_select "table tbody tr:first-child a", "Today"
  end

  private
    def weigh(date, weight_kg, user: users(:one))
      user.body_weights.create!(measured_on: date, weight_kg:)
    end
end
