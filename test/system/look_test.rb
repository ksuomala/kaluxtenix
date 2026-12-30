require "application_system_test_case"

class LookTest < ApplicationSystemTestCase
  SCREENS = { "phone" => [ 390, 844 ], "tablet" => [ 768, 1024 ], "wide" => [ 1280, 900 ] }.freeze
  LONG_NAME = "Single-arm half-kneeling landmine press with a resistance band"

  setup do
    @user = users(:one)
    @user.update!(email_address: "a.very.long.email.address.for.checking@training.example.com")
    exercises(:bench_press).update!(name: LONG_NAME, primary_muscle: "rear shoulders and upper back", notes: "Elbows in. " * 12)
    exercises(:pull_up).update!(name: "Donaudampfschifffahrtsgesellschaftskapitän")
    programs(:strength).update!(name: "Sixteen-week hypertrophy and strength block with deload weeks", starts_on: Date.current, notes: "Deload every fourth week.")
    plan_workout
    28.times { |ago| @user.body_weights.create!(measured_on: Date.current - ago, weight_kg: 128.4) unless ago.in?(3..10) }
  end

  teardown { page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false) }

  test "signed-out pages" do
    each_screen do |screen|
      check new_session_path, screen
      check new_password_path, screen
    end
  end

  test "start page, weight and programs" do
    sign_in_as @user

    each_screen do |screen|
      check root_path, screen
      check weight_path, screen
      check weight_path(date: Date.current - 1), screen
      check programs_path, screen
      check new_program_path, screen
      check planned_workout_path(@planned), screen
      check new_program_planned_workout_path(programs(:strength), week: 1, day: 3), screen
    end
  end

  test "a workout, its menus and the exercise picker" do
    workout = @planned.start_workout!(started_at: 63.minutes.ago)
    sign_in_as @user

    each_screen do |screen|
      check workout_path(workout), screen
      first("button[aria-label^='Options for']").click
      assert_button "Remove set"
      check_page "set menu, #{screen}"
      click_on "Close"
      click_on "Add exercise"
      assert_field "Search"
      check_page "exercise picker, #{screen}"
    end
  end

  test "a set that was not saved" do
    workout = @planned.start_workout!
    sign_in_as @user
    use_screen(*SCREENS["phone"])
    visit workout_path(workout)
    find_field("#{LONG_NAME}, warm-up 1, RPE").send_keys "11", :enter

    assert_text "Not saved"
    check_page "rejected set"
  end

  test "pages without any data" do
    sign_in_as User.create!(email_address: "new@example.com", password: "password")

    each_screen do |screen|
      [ root_path, weight_path, programs_path ].each { |path| check path, screen }
    end
  end

  test "an empty workout" do
    sign_in_as @user
    use_screen(*SCREENS["phone"])
    visit root_path
    click_on "Start empty workout"
    assert_text "No exercises yet."
    assert_no_text "No sets yet"
    check_page "empty workout"
  end

  test "the bars never cover what the keyboard has reached" do
    workout = @planned.start_workout!
    sign_in_as @user
    use_screen(*SCREENS["phone"])

    [ root_path, weight_path, planned_workout_path(@planned), workout_path(workout) ].each do |path|
      visit path
      40.times do
        send_keys :tab
        assert_not evaluate_script(COVERED), "#{path}: #{evaluate_script("document.activeElement.outerHTML.slice(0, 200)")}"
      end
    end
  end

  private
    COVERED = <<~JS
      (() => {
        const focused = document.activeElement.closest("label") ?? document.activeElement
        const { x, y, width, height } = focused.getBoundingClientRect()
        const top = document.elementFromPoint(x + width / 2, y + height / 2)
        return focused !== document.body && !focused.contains(top) && !top?.contains(focused)
      })()
    JS

    FAULTS = <<~JS
      (() => {
        const faults = []
        const screen = document.documentElement.clientWidth
        const touch = matchMedia("(pointer: coarse)").matches
        const root = document.querySelector("dialog:modal") ?? document.body
        const report = (fault, element) => faults.push(`${fault}: ${element.outerHTML.replace(/\\s+/g, " ").slice(0, 140)}`)

        const rgb = (color) => color.match(/[\\d.]+/g).map(Number)
        const luminance = (color) => {
          const [r, g, b] = rgb(color).map((part) => (part /= 255) <= 0.03928 ? part / 12.92 : ((part + 0.055) / 1.055) ** 2.4)
          return 0.2126 * r + 0.7152 * g + 0.0722 * b
        }
        const contrast = (one, other) => {
          const [dark, light] = [luminance(one), luminance(other)].sort((a, b) => a - b)
          return (light + 0.05) / (dark + 0.05)
        }
        const backgroundOf = (element) => {
          const { backgroundColor } = getComputedStyle(element)
          return rgb(backgroundColor)[3] === 0 ? backgroundOf(element.parentElement) : backgroundColor
        }

        if (document.documentElement.scrollWidth > screen) report("wider than the screen", document.documentElement)

        for (const element of root.querySelectorAll("*")) {
          const box = element.getBoundingClientRect()
          const style = getComputedStyle(element)
          if (box.width <= 1 || box.height <= 1 || style.opacity === "0" || !element.checkVisibility({ visibilityProperty: true }) || element.closest("svg svg, .visually-hidden")) continue

          if (box.left < -1 || box.right > screen + 1) report("outside the screen", element)
          if (style.borderRadius !== "0px") report("round corner", element)
          if (style.boxShadow !== "none" || style.textShadow !== "none" || style.filter !== "none") report("shadow or blur", element)
          if (style.backgroundImage !== "none") report("gradient or image", element)
          if (element.closest("svg")) continue

          if (element.matches("a, button, select, textarea, input")) {
            const target = (element.closest("label") ?? element).getBoundingClientRect()
            // The set number's target is wider than its column, through a pseudo-element.
            if (touch && !element.matches(".log-label") && Math.min(target.width, target.height) < 43.5) report(`target of ${target.width} x ${target.height}`, element)
            if (!(element.ariaLabel || element.labels?.length || element.textContent.trim())) report("no label", element)
          }

          const hasText = [...element.childNodes].some((node) => node.nodeType === Node.TEXT_NODE && node.textContent.trim())
          if (!hasText && !element.matches("input")) continue
          if (!element.disabled && contrast(style.color, backgroundOf(element)) < 4.5) report("low contrast", element)
          if (element.placeholder && contrast(getComputedStyle(element, "::placeholder").color, backgroundOf(element)) < 4.5) report("faint placeholder", element)
          if (style.display !== "inline" && !element.matches("input, .log-label") && element.scrollWidth > element.clientWidth + 1 && style.textOverflow !== "ellipsis") report("text runs out of its box", element)
        }
        return faults
      })()
    JS

    def check(path, screen)
      visit path
      assert_selector "h1"
      check_page "#{path}, #{screen}"
    end

    def check_page(place)
      assert_empty evaluate_script(FAULTS), place
    end

    def each_screen
      SCREENS.each do |name, size|
        use_screen(*size, touch: name != "wide")
        yield name
      end
    end

    def use_screen(width, height, touch: true)
      browser = page.driver.browser
      browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: touch)
      browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: touch)
    end

    def plan_workout
      @planned = programs(:strength).planned_workouts.create!(name: "Upper body push and pull with accessories", week: 1, day: 1)
      sets = [ { exercise: :bench_press, set_type: "warmup", target_reps_min: 10, target_load_kg: 60 } ]
      sets += [ { exercise: :bench_press, target_reps_min: 10, target_reps_max: 12, target_load_kg: 142.75, target_rpe: 8.5, rest_seconds: 600, superset_group: 1 },
        { exercise: :pull_up, target_reps_min: 10, target_reps_max: 12, target_load_kg: -22.25, rest_seconds: 90, superset_group: 1 } ] * 2
      sets += [ { exercise: :l_sit, target_seconds: 120, target_load_kg: 12.5 } ] * 2
      sets.each_with_index { |set, position| @planned.planned_sets.create!(position:, **set, exercise: exercises(set[:exercise])) }

      # From three training days on, the free days get narrow columns.
      [ 2, 5 ].each { |day| programs(:strength).planned_workouts.create!(name: "Legs", week: 1, day:) }
    end
end
