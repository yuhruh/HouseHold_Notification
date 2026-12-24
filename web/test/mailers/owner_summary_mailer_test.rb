require "test_helper"

# The summary email is sent with deliver_later, so the failure-summary job tests never render it:
# render it here, in both languages, so a missing translation fails a test instead of reaching an inbox.
class OwnerSummaryMailerTest < ActionMailer::TestCase
  test "the summary email has its lines, the link label and the link, in each language" do
    { "en" => "Details and Resend:", "zh-TW" => "詳細資料與重新傳送：" }.each do |locale, label|
      owner = users(:alex)
      owner.locale = locale
      mail = OwnerSummaryMailer.with(household: households(:home), owner:, title: "Our Home: 1 phone reminder may not have arrived",
        lines: [ "Sam · phone · 24 Dec bills reminder: not sent." ]).summary
      body = mail.body.to_s

      assert_equal [ owner.email_address ], mail.to
      assert_includes body, "- Sam · phone · 24 Dec bills reminder: not sent."
      assert_includes body, label
      assert_includes body, "/reminder_deliveries"
      assert_not_includes body, "translation_missing"
    end
  end
end
