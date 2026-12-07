# The demo account's sign-in is published for anyone to try (bin/rails demo:create), so it can't do
# what would lock the next visitor out (password, email, sign out everywhere, deleting the account or
# household), reach outside the app (invitations, Google, Drive, utility-site logins, forwarding
# addresses) or store files (photos). Each controller names its actions: `not_in_demo only: …`
module DemoGuard
  extend ActiveSupport::Concern

  class_methods do
    def not_in_demo(**options) = before_action(:refuse_in_demo, **options)
  end

  private
    def demo_user? = authenticated? && Current.user.demo?

    def refuse_in_demo
      return unless demo_user?

      respond_to do |format|
        format.html { redirect_back_or_to root_path, alert: t("demo.not_available"), status: :see_other }
        format.any { head :forbidden }
      end
    end
end
