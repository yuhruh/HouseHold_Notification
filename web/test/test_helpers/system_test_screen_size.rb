# Rails names a Selenium driver :selenium whatever its screen size, and Capybara keeps one browser per
# driver name, so every system test class shared the first class's window: a 1400×900 test could run
# at phone width, where Edit and Restock open as pages, not dialogs, and fail depending on test order.
# Each browser and screen size gets its own driver name, so each class gets the size it asks for.
module SystemTestScreenSize
  def driven_by(driver, using: :chrome, screen_size: [ 1400, 1400 ], options: {}, &capabilities)
    options = { name: :"#{driver}_#{using}_#{screen_size.join("x")}" }.merge(options)
    super
  end
end

ActionDispatch::SystemTestCase.singleton_class.prepend(SystemTestScreenSize)
