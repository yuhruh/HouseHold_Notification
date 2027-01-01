# S1: a visit counts as a person's only once the page was touched (a first scroll, tap, click or key
# press). nil = a visit from before this was asked (counted as before), false = not touched yet.
# fct_page_visit.bot_reason says why a visit was set aside: "said" (a bot that says so or fakes a
# browser), "never_ran" (nothing ran the page) or "untouched" (ran, but nobody touched it)
class AddEngagedToPageVisits < ActiveRecord::Migration[8.1]
  def change
    add_column :page_visits, :engaged, :boolean
    add_column :signup_journeys, :engaged, :boolean
    add_column :fct_page_visit, :bot_reason, :string
  end
end
