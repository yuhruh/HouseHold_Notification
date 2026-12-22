-- fct_user_area_day
-- Grain: one row = one person x one household x one day (Asia/Taipei) x one area they did something in:
--   bills    a bill added, changed or marked paid (record_events.user_id)
--   spending a spending of theirs saved (spendings.user_id)
--   vehicles a fill-up logged (fill_ups.created_by_id)
--   supplies an item added, a purchase recorded, Used tapped (created_by_id)
-- $1 = first day, $2 = last day, $3 = the key secret. Demo people and households are left out.
-- "Who uses which areas" and "by household" both come from here.
WITH real_households AS (
  SELECT h.id,
         left(encode(sha256(convert_to($3 || ':household:' || h.id, 'UTF8')), 'hex'), 16) AS household_key
  FROM households h
  WHERE NOT EXISTS (
    SELECT 1 FROM memberships m JOIN users u ON u.id = m.user_id
    WHERE m.household_id = h.id AND u.demo)
),
real_users AS (
  SELECT id, left(encode(sha256(convert_to($3 || ':user:' || id, 'UTF8')), 'hex'), 16) AS user_key
  FROM users WHERE NOT demo AND email_address IS NOT NULL
),
acts AS (
  SELECT user_id, household_id, 'bills' AS area, created_at AS at FROM record_events WHERE user_id IS NOT NULL
  UNION ALL
  SELECT user_id, household_id, 'spending', created_at FROM spendings
  UNION ALL
  SELECT created_by_id, household_id, 'vehicles', created_at FROM fill_ups WHERE created_by_id IS NOT NULL
  UNION ALL
  SELECT created_by_id, household_id, 'supplies', created_at FROM supplies WHERE created_by_id IS NOT NULL
  UNION ALL
  SELECT created_by_id, household_id, 'supplies', created_at FROM supply_purchases WHERE created_by_id IS NOT NULL
  UNION ALL
  SELECT c.created_by_id, s.household_id, 'supplies', c.created_at
  FROM supply_counts c JOIN supplies s ON s.id = c.supply_id WHERE c.created_by_id IS NOT NULL
),
by_day AS (
  SELECT user_id, household_id, area, (at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Taipei')::date AS day FROM acts
)
INSERT INTO fct_user_area_day (date_key, user_key, household_key, area)
SELECT DISTINCT to_char(d.day, 'YYYYMMDD')::int, u.user_key, h.household_key, d.area
FROM by_day d
JOIN real_users u ON u.id = d.user_id
JOIN real_households h ON h.id = d.household_id
WHERE d.day BETWEEN $1::date AND $2::date;
