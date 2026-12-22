class ApplicationController < ActionController::Base
  include Authentication
  include Localization
  include DemoGuard
  include Pundit::Authorization
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  rescue_from Pundit::NotAuthorizedError do
    head :forbidden
  end

  private

  # One more use of a feature that leaves no other trace (FeatureUse). once_a_day: a search typed letter
  # by letter, or a card that reloads as you type, counts once a day in this browser
  def count_feature(key, once_a_day: false)
    if once_a_day
      mark, today = "feature.#{key}", Analytics::Warehouse.today.iso8601
      return if session[mark] == today

      session[mark] = today
    end
    FeatureUse.count!(Current.household, key)
  end

  # The payment method a form may save (PaymentMethod is each member's own): one of yours, "new" (added with
  # the form, InlinePaymentMethod), or the one it has already, another member's included, kept as it is.
  # Any other id is dropped, so another member's method can't be picked by its id
  def own_payment_method(permitted, current_id)
    return permitted unless permitted.key?(:payment_method_id)

    id = permitted[:payment_method_id].to_s
    return permitted if id.blank? || id == InlinePaymentMethod::NEW || id == current_id.to_s

    permitted[:payment_method_id] = nil unless Current.household.payment_methods.of(Current.user).exists?(id:)
    permitted
  end
    def pundit_user = Current.membership
end
