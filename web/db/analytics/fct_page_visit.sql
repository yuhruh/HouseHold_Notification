-- fct_page_visit
-- Grain: one row = one visit to a public page by someone not signed in (VisitTracking).
-- $1 = first day, $2 = last day, $3 = { "time zone": "country code" } as JSON.
-- The country is the browser's time zone's (Europe/Madrid → ES), or none if the page didn't send one.
-- No IP address and no cookie: visitor_hash counts a visitor once a day and changes every day.
-- bot_reason, why the visit was set aside (NULL: a person's):
--   said      a bot that said so or faked a browser (page_visits.bot)
--   never_ran the page never reported back (no seconds and no zone), so nothing ran it
--   untouched it ran, but nothing scrolled, tapped, clicked or typed (engaged false; a visit from
--             before this was asked has engaged NULL and is counted as a person's)
-- is_bot: any bot_reason. Stats never counts these as visitors.
INSERT INTO fct_page_visit (date_key, page, source_key, device, country_code, visitor_hash, seconds, is_bot, bot_reason)
SELECT date_key, page, source, device, code, visitor_hash, seconds, reason IS NOT NULL, reason
FROM (
  SELECT to_char(v.visited_on, 'YYYYMMDD')::int AS date_key, v.page, v.source, v.device, z.code, v.visitor_hash, v.seconds,
         CASE WHEN v.bot THEN 'said'
              WHEN v.seconds IS NULL AND v.time_zone IS NULL THEN 'never_ran'
              WHEN v.engaged IS FALSE THEN 'untouched' END AS reason
  FROM page_visits v
LEFT JOIN jsonb_each_text($3::jsonb) AS z(zone, code) ON z.zone = v.time_zone
  WHERE v.visited_on BETWEEN $1::date AND $2::date
) visits;
