-- ==================================================================================================================================
-- 04. Feature Engineering
-- Project: Recommendation Fatigue Analysis
-- ======================================================================================================================================

-- Objective
-- Construct analytical features to investigate the relationship between repeated creator exposure and user engagement within a single day.

-- Analytical scope
-- Observation period: April 8 through May 7, 2022. 
-- Analytical time zone: Asia/Shanghai.
-- Population: 1,000 distinct users.
-- Source interactions: 11,202,839 records.

-- Source datasets
-- interactions_analytical
-- videos

-- ===================================================================================================================================
-- 1. Integrating creator and video attributes
-- ===================================================================================================================================

-- Objective
-- Associate each analytical interaction with its corresponding creator identifier and relevant video characteristics. 

-- Rationale
-- Measuring repeated creator exposure requires identifying videos originated from the same creator.
-- Video characteristics may independently influence user engagement and will support subsequent exploratory and comparative analysis.


--	1.1 Creating a new view

CREATE OR REPLACE VIEW interactions_enriched AS
SELECT 
	i.*,
	v.author_id,
	v.video_type,
	v.upload_type,
	v.video_duration, 
	v.tag
FROM
	interactions_analytical AS i
LEFT JOIN 
	videos as v
ON 
	i.video_id = v.video_id;

-- 1.2 Validating join integrity and creator coverage

-- Has the integration of video metadata preserved interaction uniqueness and user coverage while successfully association weach interaction with creator?

SELECT
	COUNT(*) total_records,
	COUNT(DISTINCT(user_id,video_id,time_ms)
	)AS distinct_user_video_timestamp_combinations, 
	COUNT(DISTINCT user_id)
	AS distinct_users,
	COUNT(DISTINCT author_id)
	AS distinct_creator,
	COUNT(DISTINCT video_id)
	AS distinct_videos,
	COUNT(*) FILTER(
		WHERE author_id IS NULL
	)AS missing_creator_identifers,
	COUNT(*) FILTER(
	WHERE video_type IS NULL
	)AS missing_video_type,
	COUNT (*) FILTER(
	WHERE tag IS NULL
	) AS missing_tag,
	COUNT(*) FILTER(
	WHERE upload_type IS NULL
	)AS missing_upload_type,
	COUNT (*) FILTER(
	WHERE video_duration IS NULL
	)AS missing_video_durations
FROM 
	interactions_enriched;

-- The metadata join preserved all 11,202,839 unique interactions and 1000 users, covering 4,237,572 videos and 1,373,536 creators. 
-- All interactions have valid creator identifiers. 
-- Missing metadata was observed in video_duration and tag

-- 1.3 Investigating the relationship between interaction duration and video metadata duration

-- Do interactions with missing video_duration also contain zero duration_ms values in the interaction logs?

SELECT
	COUNT(*) AS total_records,
	COUNT(*) FILTER(
	WHERE video_duration IS NULL
	) AS missing_metadata_duration,
	COUNT(*) FILTER(
	WHERE duration_ms= 0
	) AS zero_interaction_duration, 
	COUNT(*) FILTER(
	WHERE video_duration IS NULL 
	AND duration_ms= 0
	)AS missing_metadata_and_zero_interaction_duration,
	COUNT(*) FILTER(
	WHERE duration_ms > 0 
	AND video_duration IS NULL
	) AS missing_metadata_and_positive_interaction_duration, 
	COUNT(*) FILTER(
	WHERE duration_ms=0
	AND video_duration IS NOT NULL
	) AS available_metadata_and_zero_interaction_duration
FROM
	interactions_enriched

-- Of the 900,566 interactions with missing vieo_duration, 900,588 also recorded zero duration_ms. 
-- The two duration attributes exhibit substantial overlap, although discrepancies remain

-- Findings

-- Metadata integration preserved all 11,202,839 unique interactions across 1000 users, 4,237,572 videos and 1,373,536 creators.
-- No missing creator indetifiers, video types or upload types were identified. 

-- Metadata completeness

--  900,566 interactions contained missing video_duration values. 
-- 277,938 interactions contained missing tags. 
-- 900,876 interactions recorded zero_duration mis. 

-- Analytical decisions

-- Preserve all interactions for creator exposure sequencing. 
-- Retain both duration attributes for analytical flexibility.
-- User positive duration_ms values for watch-time ratio calculations. 
-- Retain zero-duration interactions for engagement metrics that do not require a duration denominator. 
-- Preserve missing metadata without imputation. 

