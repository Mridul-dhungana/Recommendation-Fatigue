SELECT COUNT(*) AS total_rows ,COUNT(DISTINCT video_id ) As unique_videos,
COUNT(DISTINCT author_id) As unique_creators,
COUNT (*) FILTER (WHERE video_id IS NULL) As missing_video_ids
FROM VIDEOS;

-- Findings:
-- Total records = 4,371,868
-- Unique video IDs = 4,371,868
-- Unique creator IDs = 1,407,475
-- Missing video IDs = 0
-- video_id satisfies primary key requirements.