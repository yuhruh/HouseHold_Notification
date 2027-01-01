# Home › Try the demo: one tap signs in to the shared demo account (lib/tasks/demo.rake, users.demo),
# so a visitor can look inside without signing up. DemoGuard keeps it from changing its password,
# inviting people or reaching outside the app. Marks the visitor's journey as having tried the demo.
class DemoSessionsController < ApplicationController
  include VisitTracking

  allow_unauthenticated_access
  rate_limit to: 20, within: 10.minutes, with: -> { redirect_to root_path, alert: t("auth.rate_limited") }

  def create
    return redirect_to(root_path) if authenticated?

    user = User.find_by(email_address: ENV.fetch("DEMO_EMAIL", "demo@example.com").strip.downcase, demo: true)
    return redirect_to(root_path, alert: t(".unavailable")) unless user

    start_new_session_for user
    current_journey&.tried_demo!
    redirect_to root_path
  end
end
