-- fct_member_snapshot (periodic snapshot)
-- Grain: one row = one member x one household x one day (Asia/Taipei). was_active = seen that day.
-- $1 = the day (today), $2 = the key secret (Analytics::Warehouse.secret).
-- sessions.last_seen_at keeps only each session's latest visit, so a day can't be rebuilt later:
-- this runs every hour for today, and a member once seen stays active for the day (OR).
-- Demo users and households with a demo member are left out.
INSERT INTO fct_member_snapshot (date_key, user_key, household_key, was_active)
SELECT to_char($1::date, 'YYYYMMDD')::int,
       left(encode(sha256(convert_to($2 || ':user:' || u.id, 'UTF8')), 'hex'), 16),
       left(encode(sha256(convert_to($2 || ':household:' || m.household_id, 'UTF8')), 'hex'), 16),
       EXISTS (
         SELECT 1 FROM sessions s
         WHERE s.user_id = u.id
           AND (s.last_seen_at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Taipei')::date = $1::date)
FROM memberships m
JOIN users u ON u.id = m.user_id
WHERE NOT u.demo
  AND NOT EXISTS (
    SELECT 1 FROM memberships dm JOIN users du ON du.id = dm.user_id
    WHERE dm.household_id = m.household_id AND du.demo)
ON CONFLICT (date_key, user_key, household_key)
  DO UPDATE SET was_active = fct_member_snapshot.was_active OR EXCLUDED.was_active;
