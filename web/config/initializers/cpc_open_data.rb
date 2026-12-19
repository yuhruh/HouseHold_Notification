# A fresh deploy has no 中油 prices until the nightly job: when the web server starts with none stored,
# queue the fetch now (Solid Queue runs inside Puma), so Log a fill-up has its price within a minute
Rails.application.config.after_initialize do
  next unless defined?(Rails::Server) && !Rails.env.test?

  FetchFuelPricesJob.perform_later unless FuelPrice.exists?
rescue ActiveRecord::ActiveRecordError => e
  Rails.logger.warn("[cpc] boot fetch not queued: #{e.message}")
end
