-- Engaged page view = any tracked action past the page view, or arriving from another page of
-- the site; a single section seen within 10 s of loading doesn't count (it was visible on load).

WITH excluded(page_load_id) AS (
  VALUES
    ('c4bc14c1-2d8f-47cd-b780-69a7cdb99683'),
    ('40f3213c-abd9-45c9-b48e-7d92ea27a479'),
    ('3d8b0602-c65f-4c8c-94c0-e906a4a5ef69'),
    ('e668a7ec-7aba-406e-952a-68c67d6a9fb3'),
    ('2dd6fa45-523b-4e67-afce-bb5275606866'),
    ('e3113e5d-bb53-48bb-9e65-c2fb9710909f'),
    ('17bcec95-3042-41e6-b32b-e4e6137603af'),
    ('3c9f1944-fd1b-403f-81e8-6f0c21fe0843'),
    ('c25846cd-096a-4971-b0fa-1a619703f481'),
    ('b25fef02-ce5f-4db5-aa0f-c9c8d40ea8f4'),
    ('26fa1a34-1261-46df-abdb-ca5cb79bbe5b'),
    ('24a2a2c8-48fa-4acb-8553-72408b399f7b'),
    ('b9fa6901-dba9-4216-b519-fcbf9587d51d'),
    ('86d02c9d-ce83-4958-b6ee-a7657787874c'),
    ('7957d339-453c-422a-86a6-a599395ef967')
),
filtered_events AS (
  SELECT page_load_id, ts_utc, event_name, prev_page_type, params
  FROM events
  WHERE env = 'production'
    AND is_likely_bot = 0
    AND viewport_bucket IS NOT NULL
    AND page_load_id NOT IN (SELECT page_load_id FROM excluded)
    -- my profile
    AND NOT (
      COALESCE(country, '') = 'KR'
      AND (
        (
          COALESCE(device_category, '') = 'mobile'
          AND viewport_bucket = '360–399'
          AND COALESCE(browser_lang, '') = 'en'
        )
        OR (
          COALESCE(device_category, '') = 'desktop'
          AND viewport_bucket = '1440+'
          AND COALESCE(browser_lang, '') IN ('ru', 'en')
        )
      )
    )
    -- likely bot
    AND NOT (
      viewport_bucket = '1440+'
      AND COALESCE(device_category, '') = 'mobile'
    )
),
page_loads AS (
  SELECT
    DATE(MIN(ts_utc)) AS day,
    page_load_id,
    (
      -- at least one event counts as an action
      MAX(
        CASE
          WHEN event_name NOT IN ('page_view', 'js_error',
                                  'not_found', 'section_seen') THEN 1
          WHEN event_name = 'page_view'
            AND prev_page_type IS NOT NULL
            AND prev_page_type <> 'external' THEN 1
          WHEN event_name = 'section_seen'
            AND JSON_EXTRACT(params, '$.seconds_since_load_bucket') <> '<10' THEN 1
          ELSE 0
        END
      ) = 1
      -- or at least two sections were seen
      OR SUM(CASE WHEN event_name = 'section_seen' THEN 1 ELSE 0 END) >= 2
    ) AS is_engaged
  FROM filtered_events
  GROUP BY page_load_id
),
date_bounds AS (
  SELECT MIN(day) AS min_day, MAX(day) AS max_day
  FROM page_loads
)
SELECT
  MAX(DATE(p.day, 'weekday 0', '-6 days'), b.min_day) AS week_start,
  MIN(DATE(p.day, 'weekday 0'), b.max_day) AS week_end,
  COUNT(*) AS page_views,
  SUM(p.is_engaged) AS engaged_page_views
FROM page_loads AS p
CROSS JOIN date_bounds AS b
GROUP BY DATE(p.day, 'weekday 0', '-6 days')
ORDER BY week_start;
