require "test_helper"

# Capybara 3.40 ends its reset by clearing the origin "*", which Chrome 159 rejects.
Capybara::Selenium::Driver::ChromeDriver.prepend(Module.new do
  def reset!
    clear_storage if @browser
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    delete_all_cookies
  end
end)

Capybara.enable_aria_label = true
# Ten browsers at once make the default two seconds too short.
Capybara.default_max_wait_time = 10

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # A click lands beside its button while the page is still scrolling smoothly.
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 900 ] do |options|
    options.add_argument "force-prefers-reduced-motion"
    # GitHub's machines have no mouse, and without one the logging page behaves as on a phone.
    options.add_argument "blink-settings=primaryHoverType=2,availableHoverTypes=2,primaryPointerType=4,availablePointerTypes=4"
  end

  # Other tests run without it, so a page that forgets the token would only fail in production.
  setup { ActionController::Base.allow_forgery_protection = true }
  teardown { ActionController::Base.allow_forgery_protection = false }

  # The browser outlives a test, and so would an emulated screen.
  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  private
    def sign_in_as(user)
      visit new_session_path
      fill_in "Email address", with: user.email_address
      fill_in "Password", with: "password"
      click_on "Sign in"
      assert_selector "nav[aria-label=Main]"
    end

    # Chrome does not make a window narrower than 500 px, so this emulates the device instead.
    def use_phone_screen
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 1, mobile: true)
    end
end
