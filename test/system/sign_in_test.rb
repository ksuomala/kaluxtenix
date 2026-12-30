require "application_system_test_case"

class SignInTest < ApplicationSystemTestCase
  teardown { page.driver.browser.execute_cdp("Emulation.setTimezoneOverride", timezoneId: "") }

  test "signing in stores the browser's time zone and opens the log" do
    page.driver.browser.execute_cdp("Emulation.setTimezoneOverride", timezoneId: "Europe/Helsinki")
    sign_in_as users(:one)

    assert_selector "h1", text: "Log"
    assert_equal "Europe/Helsinki", users(:one).reload.time_zone
  end

  test "a wrong password says so" do
    visit root_path
    fill_in "Email address", with: users(:one).email_address
    fill_in "Password", with: "wrong password"
    click_on "Sign in"

    assert_selector "[role=alert]", text: "Wrong email address or password."
    assert_field "Email address", with: users(:one).email_address
  end

  test "signing out from the program list" do
    sign_in_as users(:one)
    click_on "Program"
    click_on "All programs"
    click_on "Sign out"

    assert_button "Sign in"
    assert_no_selector "nav"
  end
end
