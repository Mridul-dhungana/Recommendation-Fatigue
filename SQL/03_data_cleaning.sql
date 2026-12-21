-- ========================================================================
-- 03. Data Cleaning 
-- Project: Recommendation Fatigue Analysis
-- ========================================================================

-- Objective
-- Prepare a consistent analytical dataset for investigating repeated creator 
-- exposure and user engagement. 

--1. Removing duplicate interactions while excluding redundant date and hour attributes

-- Objective
-- Remove redundant interaction records while preserving distinct engagement information

-- Rationale
-- Previous validation identified exact duplicates and repeated records differing only in 
-- interaction_date and hourmin.

-- Both interaction_date and hourmin are excluded because consistent dates and hours will be derived
-- from time_ms

-- Records containing conflicting engagement attributes are retained for subsequent conflict resolution.

CREATE OR REPLACE VIEW interactions_deduplicated AS
SELECT
	DISTINCT
		user_id,
		video_id, 
		time_ms,
		is_click,
		is_like, 
		is_follow, 
		is_comment,
		is_forward, 
		is_hate, 
		long_view, 
		play_time_ms, 
		duration_ms, 
		profile_stay_time, 
		comment_stay_time, 
		is_profile_enter, 
		is_rand, 
		tab
FROM 
interactions;


-- 1.2 Quantifying the impact of deduplication
-- How many records were removed through deduplication and what percentage of the original dataset do they represent?

WITH record_counts AS(
	SELECT 
		(SELECT COUNT(*) FROM interactions)
			AS original_records, 
		(SELECT COUNT(*) FROM interactions_deduplicated)
			AS deduplicated_records
)

SELECT
	original_records, 
	deduplicated_records,
	(original_records-deduplicated_records)
		AS records_removed, 
	ROUND(	
		(original_records - deduplicated_records)* 100.0/ original_records, 2
		) AS records_removed_pct
FROM 
	record_counts;

-- 1.3 Validating the remaining conflicting interaction combinations

-- Did the deduplication process preserve the previously identified conflicting interaction combinations?

WITH interaction_combination AS(
		SELECT 
			user_id, 
			video_id,
			time_ms,
			COUNT(*) AS total_records
		FROM
			interactions_deduplicated
		GROUP BY
			user_id, 
			video_id,
			time_ms		
),
combination_calculation AS(
	SELECT 
		COUNT(*)
			AS total_interaction_combinations, 
		COUNT(*) FILTER (
			WHERE total_records = 1
		)AS non_conflicting_combinations, 
		COUNT(*) FILTER(
			WHERE total_records > 1
		)AS conflicting_combinations,
		max(total_records) 
		AS maximum_records_per_combination,
		SUM(total_records) FILTER(
			WHERE total_records > 1
		)AS records_in_conflicting_combinations
	FROM interaction_combination
)

SELECT 
	total_interaction_combinations, 
	non_conflicting_combinations, 
	conflicting_combinations,
	maximum_records_per_combination,
	records_in_conflicting_combinations
FROM 
	combination_calculation

-- 1.4 Deduplication results and validation

-- Findings
-- The original interactions table contained 11713045 records. 
-- Deduplication across 17 retained attributes reduced the record count to 11611979. 
-- A total of 101066 redundant records (0.86%) were excluded from the analytical view. 

-- Post deduplication validation
-- 11611825 distinct user-video-timestamp combinations remain. 
-- Of these 11611671 are nonconflicting while 154 contain conflicting attributes. 
-- Each conflicting combination contain exactly two distinct records, accounting for 308 records. 

-- Analytical decision
-- Retain conflicting records for subsequent conflict resolution and exposure sequencing.
-- Preserve the original interaction table. 

