# This browser subscribes (from a tap on "Enable notifications") or a device is removed (PRD §13, §16)
class PushSubscriptionsController < ApplicationController
  # A push service the app doesn't accept answers "refused": the page says it isn't the member's settings,
  # the owner's "wasn't delivered" line says they tried (User#push_refused_at), and it's reported
  def create
    attrs = params.require(:subscription).permit(:endpoint, keys: %i[p256dh auth])
    subscription = PushSubscription.subscribe!(user: Current.user, session: Current.session, params: attrs, user_agent: request.user_agent)
    Current.user.update_columns(push_refused_at: nil, push_refused_device: nil) if Current.user.push_refused_at
    render json: { id: subscription.id, label: subscription.device_label }, status: :created
  rescue ActiveRecord::RecordInvalid => e
    return head(:unprocessable_content) unless e.record.errors.of_kind?(:endpoint, :invalid)

    refused(attrs[:endpoint])
  rescue ActionController::ParameterMissing, KeyError
    head :unprocessable_content
  end

  private

  def refused(endpoint)
    host = (URI.parse(endpoint.to_s).host rescue nil)
    Rails.error.report(PushSubscription::Refused.new("push service not accepted: #{host}"), handled: true, context: { user_id: Current.user.id, host: })
    Current.user.update_columns(push_refused_at: Time.current, push_refused_device: PushSubscription.label_for(request.user_agent))
    render json: { reason: "refused" }, status: :unprocessable_content
  end

  public

  # "Disable on this browser": the browser knows its endpoint, not our id
  def destroy_current
    Current.user.push_subscriptions.where(endpoint: params.require(:endpoint)).destroy_all
    head :no_content
  end

  def destroy
    Current.user.push_subscriptions.find(params[:id]).destroy!
    respond_to do |format|
      format.html { redirect_to account_path(anchor: "devices"), notice: t(".removed") }
      format.json { head :no_content }
    end
  end
end
