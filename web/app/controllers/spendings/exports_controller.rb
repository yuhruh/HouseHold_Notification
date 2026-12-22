# Spending › Export: your own spending as a CSV. From the sheet: pick=all, pick=2025 (a year), or
# pick=range&from=2019-01&to=2019-12. From Find (find=1): exactly what Find found, its words and
# filters (SpendingFind). Without JavaScript, or opened on its own, the sheet's choices as a page. Only
# ever the person's own spending; nothing is changed
class Spendings::ExportsController < ApplicationController
  include HouseholdScoped
  include SpendingFind

  def show
    authorize Spending, :index?
    @months = own_spendings.group(Arel.sql("TO_CHAR(spendings.spent_on, 'YYYY-MM')")).count.sort.to_h
    respond_to do |format|
      format.html
      format.csv do
        count_feature("spending.export")
        scope, name = params[:find].present? ? [ find_search.scope, "find-#{Current.household.today.iso8601}" ] : chosen_dates
        export = Spendings::CsvExport.new(scope, name:)
        send_data export.to_csv, type: "text/csv; charset=utf-8", filename: export.filename
      end
    end
  end

  private
    # The sheet's choice: [the spendings, the file's name part]
    def chosen_dates
      pick = params[:pick].to_s
      if pick.match?(/\A\d{4}\z/)
        [ own_spendings.where(spent_on: Date.new(pick.to_i).all_year), pick ]
      elsif pick == "range"
        from, to = [ month(:from), month(:to) ].compact.sort
        from ||= @months.keys.first.then { it ? Date.strptime(it, "%Y-%m") : Current.household.today.beginning_of_month }
        to ||= from
        [ own_spendings.where(spent_on: from..to.end_of_month), "#{from.strftime('%Y-%m')}-#{to.strftime('%Y-%m')}" ]
      else
        years = @months.keys.map { it.first(4) }.uniq
        [ own_spendings, years.empty? ? "all" : [ years.first, years.last ].uniq.join("-") ]
      end
    end

    def month(key)
      Date.strptime(params[key].to_s, "%Y-%m") if params[key].to_s.match?(/\A\d{4}-\d{2}\z/)
    rescue Date::Error
      nil
    end
end
