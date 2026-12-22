-- fct_reminder_day
-- Grain: one row = one day (the reminder run's run_on) x one channel (email, web_push, in_app).
-- $1 = first day, $2 = last day. Reminders to demo users are left out.
-- Why a reminder failed is read from its error, which is always written in English
-- (config/locales/reminders.en.yml: push.no_device, push.refused). Analytics::WarehouseTest keeps them in step.
INSERT INTO fct_reminder_day
  (date_key, channel, sent, failed, resolved, resent, failed_no_device, failed_refused, failed_other)
SELECT to_char(d.run_on, 'YYYYMMDD')::int, d.channel,
       count(*) FILTER (WHERE d.status = 'sent'),
       count(*) FILTER (WHERE d.status = 'failed'),
       count(*) FILTER (WHERE d.status = 'resolved'),
       count(*) FILTER (WHERE d.resent_at IS NOT NULL),
       count(*) FILTER (WHERE d.status = 'failed' AND d.error ILIKE '%no device has notifications%'),
       count(*) FILTER (WHERE d.status = 'failed' AND d.error ILIKE '%didn''t accept%'),
       count(*) FILTER (WHERE d.status = 'failed'
                          AND coalesce(d.error, '') NOT ILIKE '%no device has notifications%'
                          AND coalesce(d.error, '') NOT ILIKE '%didn''t accept%')
FROM reminder_deliveries d
JOIN users u ON u.id = d.user_id
WHERE d.run_on BETWEEN $1::date AND $2::date
  AND NOT u.demo
GROUP BY d.run_on, d.channel;
