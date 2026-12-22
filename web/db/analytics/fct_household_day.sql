-- fct_household_day
-- Grain: one row = one household x one day (Asia/Taipei) with any activity. Days with none get no row.
-- $1 = first day, $2 = last day, $3 = the key secret (Analytics::Warehouse.secret).
-- Counts only: no titles, amounts, notes or names. Households with a demo member are left out.
-- Bills with no due date count as paid on time: they can't be late.
-- supplies_bought: purchases recorded (by hand or from an invoice); supplies_added: new items.
WITH real_households AS (
  SELECT h.id,
         left(encode(sha256(convert_to($3 || ':household:' || h.id, 'UTF8')), 'hex'), 16) AS household_key
  FROM households h
  WHERE NOT EXISTS (
    SELECT 1 FROM memberships m JOIN users u ON u.id = m.user_id
    WHERE m.household_id = h.id AND u.demo)
),
activity AS (
  SELECT household_id,
         (created_at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Taipei')::date AS day,
         (import_batch_id IS NULL)::int AS bills_added,
         (import_batch_id IS NOT NULL)::int AS bills_imported,
         0 AS bills_paid_on_time, 0 AS bills_paid_late, 0 AS spendings_added, 0 AS fill_ups_added, 0 AS supplies_used,
         0 AS supplies_bought, 0 AS supplies_added
  FROM records
  UNION ALL
  SELECT household_id, paid_on,
         0, 0, (due_on IS NULL OR paid_on <= due_on)::int, (paid_on > due_on)::int, 0, 0, 0, 0, 0
  FROM records WHERE paid_on IS NOT NULL
  UNION ALL
  SELECT household_id, (created_at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Taipei')::date,
         0, 0, 0, 0, 1, 0, 0, 0, 0
  FROM spendings WHERE spending_import_id IS NULL
  UNION ALL
  SELECT household_id, (created_at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Taipei')::date,
         0, 0, 0, 0, 0, 1, 0, 0, 0
  FROM fill_ups WHERE fill_up_import_id IS NULL
  UNION ALL
  SELECT s.household_id, (c.counted_at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Taipei')::date,
         0, 0, 0, 0, 0, 0, c.used_count, 0, 0
  FROM supply_counts c JOIN supplies s ON s.id = c.supply_id
  WHERE c.used_one
  UNION ALL
  SELECT household_id, (created_at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Taipei')::date,
         0, 0, 0, 0, 0, 0, 0, 1, 0
  FROM supply_purchases
  UNION ALL
  SELECT household_id, (created_at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Taipei')::date,
         0, 0, 0, 0, 0, 0, 0, 0, 1
  FROM supplies
)
INSERT INTO fct_household_day
  (date_key, household_key, bills_added, bills_imported, bills_paid_on_time, bills_paid_late,
   spendings_added, fill_ups_added, supplies_used, supplies_bought, supplies_added)
SELECT to_char(a.day, 'YYYYMMDD')::int, h.household_key,
       sum(a.bills_added), sum(a.bills_imported), sum(a.bills_paid_on_time), sum(a.bills_paid_late),
       sum(a.spendings_added), sum(a.fill_ups_added), sum(a.supplies_used), sum(a.supplies_bought), sum(a.supplies_added)
FROM activity a
JOIN real_households h ON h.id = a.household_id
WHERE a.day BETWEEN $1::date AND $2::date
GROUP BY a.day, h.household_key;
