# Tips (layouts/tips_controller.js): each points at one spot on the page, found by its data-tip.
# `auto` tips show by themselves the first time someone reaches them (once per person, User#seen_tips,
# one at a time); the ? in the header walks all of a page's tips, in this order, any time.
# Only the household's lists and a bill's page have tips, so forms stay as they are
module TipsHelper
  def page_tips
    return [] unless Current.household && Current.user
    @page_tips ||= begin
      writer = Current.membership&.can_write?
      tips = []
      case [ controller_path, action_name ]
      in [ "pending", "show" ] | [ "records", "index" ] | [ "households", "show" ]
        tips << tip(:bills, auto: false)
      in [ "supplies", "index" ]
        tips << tip(:used_one) if writer
      in [ "records", "show" ]
        tips << tip(:record_payment) if writer && @record && !@record.settled && !@record.maintenance?
      in [ "dashboards", "show" ]
        tips << tip(:analysis)
      else
        return []
      end
      tips << tip(:new) if writer
      tips
    end
  end

  private
    def tip(key, auto: true)
      { key: key.to_s, title: t("tips.#{key}.title"), body: t("tips.#{key}.body"), auto: auto && !Current.user.seen_tip?(key.to_s) }
    end
end
