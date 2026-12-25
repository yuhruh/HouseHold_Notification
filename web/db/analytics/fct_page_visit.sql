-- fct_page_visit
-- Grain: one row = one visit to a public page by someone not signed in (VisitTracking).
-- $1 = first day, $2 = last day, $3 = { "time zone": "country code" } as JSON.
-- The country is the browser's time zone's (Europe/Madrid → ES), or none if the page didn't send one.
-- No IP address and no cookie: visitor_hash counts a visitor once a day and changes every day.
-- is_bot: a bot that said so or faked a browser (page_visits.bot), or a page that never reported back
-- (no seconds and no zone), so nothing ran it. Stats never counts these as visitors.
INSERT INTO fct_page_visit (date_key, page, source_key, device, country_code, visitor_hash, seconds, is_bot)
SELECT to_char(v.visited_on, 'YYYYMMDD')::int, v.page, v.source, v.device, z.code, v.visitor_hash, v.seconds,
       v.bot OR (v.seconds IS NULL AND v.time_zone IS NULL)
FROM page_visits v
LEFT JOIN jsonb_each_text($3::jsonb) AS z(zone, code) ON z.zone = v.time_zone
WHERE v.visited_on BETWEEN $1::date AND $2::date;
