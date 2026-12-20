ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require_relative "test_helpers/session_test_helper"
require_relative "test_helpers/omniauth_test_helper"
require_relative "test_helpers/reauth_test_helper"
require_relative "test_helpers/photo_test_helper"
require_relative "test_helpers/fake_drive"
require_relative "test_helpers/bill_pdf_sample"
require_relative "test_helpers/vehicle_test_helper"
require_relative "test_helpers/real_bills_helper"
require_relative "test_helpers/scooter_helper_file"
require_relative "test_helpers/cwmoney_file"
require_relative "test_helpers/chrome_storage_reset"
require_relative "test_helpers/system_test_browser"

# Tests never reach 中油: with no price stored, Log a fill-up's on-the-spot fetch gets nothing
Vehicles::CpcOpenData.fetcher = ->(_url) { nil }

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all
    include PhotoTestHelper
    include VehicleTestHelper
    include RealBillsHelper
    include ScooterHelperFile
    include CwmoneyFile

    # rate_limit counters live in the controllers' memory store; start each test from zero
    setup { ActionController::Base.cache_store.clear }
  end
end
