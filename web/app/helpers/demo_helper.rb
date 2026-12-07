# The shared demo account (bin/rails demo:create; DemoGuard refuses these actions on the server). Its
# pages show a Demo bar, and what it can't do stays in view, greyed and dashed with a lock and
# "Not in the demo", so visitors still see what the app does.
module DemoHelper
  LOCK_ICON = '<svg class="h-4 w-4 shrink-0" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/></svg>'.html_safe.freeze

  def demo_account? = authenticated? && Current.user.demo?

  # A disabled fieldset turns off every field and button inside it, forms from button_to included;
  # .demo-locked greys them. note: false leaves out the line, for a spot that already has one
  def demo_lock(note: true, &block)
    content = capture(&block)
    return content unless demo_account?

    tag.fieldset(disabled: true, class: "demo-locked") do
      note ? content + tag.p(LOCK_ICON + tag.span(t("demo.locked")), class: "demo-lock-note") : content
    end
  end
end
