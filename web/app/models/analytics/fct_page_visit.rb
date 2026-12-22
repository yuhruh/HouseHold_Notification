# One visit to a public page, without its IP address. Built from page_visits by Analytics::Warehouse
class Analytics::FctPageVisit < ApplicationRecord
  self.table_name = "fct_page_visit"
end
