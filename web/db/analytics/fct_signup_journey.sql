-- fct_signup_journey
-- Grain: one row = one way to sign up (signup_journeys): an accumulating snapshot. Every night each
-- journey still in signup_journeys is written again and its steps can only fill in, never empty, so
-- a row stays when its journey is deleted (90 days without signing up, or the account deleted).
-- $1 = the key secret (Analytics::Warehouse.secret), $2 = { "time zone": "country code" } as JSON.
-- first_entry: the person has added something themselves (a bill change, spending, fill-up, supplies).
-- is_bot: it never tried the demo or signed up, and none of its pages reported back (nothing ran it)
-- or none was touched (engaged false; NULL on journeys from before this was asked).
INSERT INTO fct_signup_journey
  (journey_key, first_date_key, source_key, landing, device, country_code, saw_features, saw_guide,
   tried_demo, viewed_signup, signed_up_date_key, confirmed, first_entry, user_key, is_bot)
SELECT left(encode(sha256(convert_to($1 || ':journey:' || j.id, 'UTF8')), 'hex'), 16),
       to_char((j.first_seen_at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Taipei')::date, 'YYYYMMDD')::int,
       j.source, j.landing, j.device, z.code,
       j.features_at IS NOT NULL, j.guide_at IS NOT NULL, j.demo_at IS NOT NULL, j.signup_view_at IS NOT NULL,
       to_char((j.signed_up_at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Taipei')::date, 'YYYYMMDD')::int,
       u.email_confirmed_at IS NOT NULL,
       u.id IS NOT NULL AND (
         EXISTS (SELECT 1 FROM record_events e WHERE e.user_id = u.id)
         OR EXISTS (SELECT 1 FROM spendings s WHERE s.user_id = u.id)
         OR EXISTS (SELECT 1 FROM fill_ups f WHERE f.created_by_id = u.id)
         OR EXISTS (SELECT 1 FROM supplies s WHERE s.created_by_id = u.id)
         OR EXISTS (SELECT 1 FROM supply_counts c WHERE c.created_by_id = u.id)),
       CASE WHEN u.id IS NOT NULL THEN left(encode(sha256(convert_to($1 || ':user:' || u.id, 'UTF8')), 'hex'), 16) END,
       (j.reported_at IS NULL OR j.engaged IS FALSE) AND j.signed_up_at IS NULL AND j.demo_at IS NULL
FROM signup_journeys j
LEFT JOIN users u ON u.id = j.user_id
LEFT JOIN jsonb_each_text($2::jsonb) AS z(zone, code) ON z.zone = j.time_zone
ON CONFLICT (journey_key) DO UPDATE SET
  country_code = COALESCE(EXCLUDED.country_code, fct_signup_journey.country_code),
  saw_features = fct_signup_journey.saw_features OR EXCLUDED.saw_features,
  saw_guide = fct_signup_journey.saw_guide OR EXCLUDED.saw_guide,
  tried_demo = fct_signup_journey.tried_demo OR EXCLUDED.tried_demo,
  viewed_signup = fct_signup_journey.viewed_signup OR EXCLUDED.viewed_signup,
  signed_up_date_key = COALESCE(EXCLUDED.signed_up_date_key, fct_signup_journey.signed_up_date_key),
  confirmed = fct_signup_journey.confirmed OR EXCLUDED.confirmed,
  first_entry = fct_signup_journey.first_entry OR EXCLUDED.first_entry,
  user_key = COALESCE(EXCLUDED.user_key, fct_signup_journey.user_key),
  is_bot = EXCLUDED.is_bot;
