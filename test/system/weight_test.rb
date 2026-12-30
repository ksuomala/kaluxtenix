require "application_system_test_case"

class WeightTest < ApplicationSystemTestCase
  setup { sign_in_as users(:one) }

  test "the first weight ever, typed with a comma and saved with Enter" do
    click_on "Weight"
    assert_text "Enter a weight in kg"
    assert_no_button "Save"

    find_field("Weight today, kg").send_keys "80,4", :enter

    assert_text "Saved today"
    assert_field "Weight today, kg", with: "80.4"
    assert_equal [ [ "Today", "80.4", "80.40" ] ], rows
    assert_equal 80.4, users(:one).body_weights.sole.weight_kg
  end

  test "changing today's weight with the button" do
    weigh 7 => 81, 0 => 80
    visit weight_path
    assert_text "−1.00 kg"
    assert_no_button "Save"

    fill_in "Weight today, kg", with: "81"
    click_on "Save 81.0 kg"

    assert_text "Saved today"
    assert_text "0.00 kg"
    assert_equal 81, users(:one).body_weights.find_by!(measured_on: Date.current).weight_kg
  end

  test "correcting an earlier day from the list, then deleting it" do
    weigh 2 => 88.1, 0 => 80
    visit weight_path
    find("td", text: "88.10").click

    field = find_field("Weight #{day(2)}, kg", with: "88.1")
    assert_equal field, evaluate_script("document.activeElement")
    field.send_keys "80.1", :enter

    assert_text "Saved 80.1 kg for #{day(2)}."
    assert_equal [ "80.0", "–", "80.1" ], rows.map(&:second)

    click_on (Date.current - 2).strftime("%a %-d %b")
    click_on "Delete"
    within("dialog", text: "Delete 80.1 kg for #{day(2)}?") { click_on "Cancel" }
    assert_equal [ "80.0", "–", "80.1" ], rows.map(&:second)

    click_on "Delete"
    within("dialog") { click_on "Delete weight" }

    assert_text "Deleted the weight for #{day(2)}."
    assert_equal [ "80.0" ], rows.map(&:second)
  end

  test "adding a missed day by choosing its date" do
    weigh 0 => 80
    visit weight_path
    fill_in "Add or correct another day", with: Date.current - 4
    click_on "Open day"

    fill_in "Weight #{day(4)}, kg", with: "81.2"
    click_on "Save 81.2 kg"

    assert_text "Saved 81.2 kg for #{day(4)}."
    assert_equal "81.2", rows.last.second
  end

  test "something that is not a weight is explained and not sent" do
    weigh 1 => 80
    visit weight_path
    field = find_field("Weight today, kg")

    [ "", "abc", "804" ].each do |text|
      field.fill_in with: text
      field.send_keys :enter

      assert_selector "[role=alert]", text: "Enter a weight between 30 and 300 kg"
      assert_equal text, field.value
      assert_no_button "Save"
    end

    field.fill_in with: "80.4"
    assert_no_selector "[role=alert]"
    assert_button "Save 80.4 kg"
    assert_equal 1, users(:one).body_weights.count
  end

  test "a problem with an earlier day leaves no gap beside Delete" do
    weigh 1 => 80
    use_phone_screen
    visit weight_path(date: Date.yesterday)
    find_field("Weight #{day(1)}, kg").send_keys "804", :enter

    problem, delete = find("[role=alert]").native.rect, find_button("Delete").native.rect
    assert_equal [ problem.y, problem.height ], [ delete.y, delete.height ]
  end

  test "a weight that could not be sent stays in the field" do
    visit weight_path
    execute_script "window.fetch = () => Promise.reject(new TypeError('offline'))"
    find_field("Weight today, kg").send_keys "80.4", :enter

    assert_selector "[role=alert]", text: "No connection. Not saved yet"
    assert_field "Weight today, kg", with: "80.4"
    assert_button "Save 80.4 kg"
  end

  test "a weight that could not be deleted says so" do
    weigh 1 => 80
    visit weight_path(date: Date.yesterday)
    execute_script "window.fetch = () => Promise.reject(new TypeError('offline'))"
    click_on "Delete"
    within("dialog") { click_on "Delete weight" }

    assert_selector "[role=alert]", text: "No connection. Not deleted yet"
  end

  test "a page left open overnight asks for the new day's weight" do
    weigh 0 => 80
    visit weight_path
    assert_text "Saved today"

    travel_to 1.day.from_now
    execute_script <<~JS
      Date.prototype.toDateString = () => "tomorrow"
      document.dispatchEvent(new Event("visibilitychange"))
    JS

    assert_text "Last weighed"
    assert_field "Weight today, kg", with: ""
  end

  test "fits a phone" do
    weigh (0..27).to_h { |days_ago| [ days_ago, 100 + (days_ago % 3) ] }
    use_phone_screen
    visit weight_path

    assert_selector "svg[role=img]"
    assert_equal 390, evaluate_script("document.documentElement.scrollWidth")
  end

  test "a weight typed while the page is loading slowly is not lost" do
    visit weight_path
    click_on "Log"
    assert_selector "h1", text: "Log"

    page.driver.browser.execute_cdp("Network.enable")
    page.driver.browser.execute_cdp("Network.emulateNetworkConditions", offline: false, latency: 800, downloadThroughput: -1, uploadThroughput: -1)
    click_on "Weight"
    fill_in "Weight today, kg", with: "79.9"
    assert_no_selector "html[aria-busy]"
    assert_field "Weight today, kg", with: "79.9"
  ensure
    page.driver.browser.execute_cdp("Network.emulateNetworkConditions", offline: false, latency: 0, downloadThroughput: -1, uploadThroughput: -1)
  end

  private
    def weigh(weights)
      weights.each { |days_ago, weight_kg| users(:one).body_weights.create!(measured_on: Date.current - days_ago, weight_kg:) }
    end

    def day(days_ago)
      date = Date.current - days_ago
      date.strftime(date.year == Date.current.year ? "%A %-d %B" : "%A %-d %B %Y")
    end

    def rows
      all(".weight-days tbody tr").map { |row| row.all("th, td").map(&:text) }
    end
end
