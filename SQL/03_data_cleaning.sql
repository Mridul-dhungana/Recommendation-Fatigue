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
	combination_calculation;

-- 1.4 Deduplication results and validation

-- Findings
-- The original interactions table contained 11713045 records. 
-- Deduplication across 17 retained attributes reduced the record count to 11611979. 
-- A total of 101066 redundant records (0.86%) were excluded from the analytical view. 

-- Post deduplication validation
-- 11,611,825 distinct user-video-timestamp combinations remain. 
-- Of these 11,611,671 are nonconflicting while 154 contain conflicting attributes. 
-- Each conflicting combination contain exactly two distinct records, accounting for 308 records. 

-- Analytical decision
-- Retain conflicting records for subsequent conflict resolution and exposure sequencing.
-- Preserve the original interaction table. 


-- ========================================================================
-- 2. Standardizing interaction timestamps
-- ========================================================================

-- Objective
-- Establish a consistent temporal reference for chronological
-- interaction sequencing and daily creator exposure analysis.

-- Rationale
-- Previous validation identified discrepancies between
-- recorded interaction dates and timestamp-derived dates.

-- Deriving temporal attributes from time_ms ensures
-- consistency between daily exposure grouping and
-- chronological interaction sequencing.

-- Asia/Shanghai is used as the analytical time zone.


-- 2.1 Creating standardized temporal attributes

CREATE OR REPLACE VIEW interactions_standardized AS
WITH converted_timestamp AS (
    SELECT
        *,
        TO_TIMESTAMP(time_ms / 1000.0)
            AT TIME ZONE 'Asia/Shanghai'
            AS interactions_timestamp
    FROM
        interactions_deduplicated
)

SELECT
    *,
    EXTRACT(
        HOUR FROM interactions_timestamp
    )::INTEGER AS interaction_hour,
    interactions_timestamp::DATE
        AS interaction_date
FROM
    converted_timestamp;


-- 2.2 Validating standardized temporal attributes

-- Has timestamp standardization preserved the record
-- count and produced complete, valid temporal attributes?

SELECT
    COUNT(*) AS total_records,

    COUNT(*) FILTER (
        WHERE interactions_timestamp IS NULL
    ) AS missing_timestamps,

    COUNT(*) FILTER (
        WHERE interaction_date IS NULL
    ) AS missing_dates,

    COUNT(*) FILTER (
        WHERE interaction_hour IS NULL
    ) AS missing_hours,

    COUNT(*) FILTER (
        WHERE interaction_hour NOT BETWEEN 0 AND 23
    ) AS invalid_hours,

    MIN(interaction_date) AS earliest_interaction_date,

    MAX(interaction_date) AS latest_interaction_date,

    COUNT(DISTINCT interaction_date)
        AS distinct_interaction_days
FROM
    interactions_standardized;

-- Timestamp standardization preserved all 11,611,979 records.
-- No missing or invalid temporal attributes were identified. 
-- The derived observation period increased from 31 to 32 days requiring further investigation of observation boundaries. 

-- 2.3 Investigating observation period boundaries

-- Does the timetamp-derived observation period contain partial days that could influence daily creator exposure analysis?
SELECT
	interaction_date,
	COUNT( DISTINCT 
		interaction_hour
	) AS distinct_active_hours,
	COUNT (*) as total_users, 
	COUNT (DISTINCT user_id) AS distinct_users, 
	MIN(interactions_timestamp) AS earliest_timestamp, 
	MAX(interactions_timestamp) AS latest_timestamp
FROM
	interactions_standarized
GROUP BY
	interaction_date

-- April 7 contains only two active hours and 2224 interaction records, indicating partial-day coverage. 
-- Arpil 8 through May 7 contain activity across all 24 hours, with timestamps extending close to midnight. 
-- May 8 contains 24 active hours, although the final recorded interaction occured at 23:52:09.

-- 2.4 Quantifying the impact of the proposed observation window
WITH impact_observation AS(	
	SELECT 
		COUNT(*) 
			AS total_records,
		COUNT(*) FILTER (
			WHERE interaction_date <> '2022-04-07'
		) AS records_excluding_april_7,
		COUNT(*) FILTER(
			WHERE interaction_date <> '2022-05-08'
		)AS records_excluding_may_8,
		COUNT(DISTINCT user_id) FILTER (
		WHERE interaction_date <> '2022-04-07'	
			AND interaction_date <> '2022-05-08'
		)AS distinct_users_retained,
		COUNT(DISTINCT
			interaction_date
		) FILTER (
			WHERE interaction_date <> '2022-04-07'	
			AND interaction_date <> '2022-05-08'
		) AS distinct_observation_days_retained,
		COUNT(*) FILTER (
		WHERE interaction_date BETWEEN '2022-04-08' AND '2022-05-07'
		)AS total_retained_records,
		COUNT(*)FILTER (
		WHERE interaction_date= '2022-04-07' 
			OR interaction_date= '2022-05-08'
		)AS excluded_records
		
	FROM
		interactions_standardized
)

SELECT 
	total_records,
	records_excluding_april_7,
	records_excluding_may_8,
	total_retained_records,
	ROUND(
		total_retained_records  * 100.0 / 
			NULLIF (total_records, 0), 2
	)AS retained_records_pct,
	excluded_records,
	ROUND(
		excluded_records  * 100.0 / 
			NULLIF (total_records, 0), 2
	)AS excluded_records_pct,
	distinct_users_retained,
	distinct_observation_days_retained

FROM
	impact_observation

--2.5 Timestamp standardization results and analytical decisions

-- Findings

-- Timestamp standardization preserved all 11,611,979 records without introducing missing temporal values or invalid interaction hours.
-- The derived observation period spans 32 distinct days, from Arpil 7 to May 8, 2022. 
-- April 7 contains only two active hours, while the final recorded interaction of May 8 occurred at 23:52:09. 
-- April 8 through May 7 recorded activity across all 24 hours of each day. 

-- Observation window impact

-- The proposed 30-day observation window retains 11,202,991 records(96.48%) and all 1000 users. 
-- 408,988 records (3.52%) fall outside this window.

-- Analytical decisions

-- Use timestamp- derived temporal attributes for chronological sequencing and daily exposure analysis.
-- Adopy April 8 through May 7, 2022, as the primary observation window to reduce potential bias associated with incomplete boundary days. 
-- Preserve all records in the standardized view. Apply the observation window during analytical dataset preparation. 


-- ============================================================================================================
-- 3. Identifying and flagging conflicting interaction records
-- ============================================================================================================

-- Objective

-- Identify interaction records containing conflicting attributes within identical user-video-timestamp combinations. 

-- Rationale

-- Previous validation identified 154 condlicting combinations involving 308 records after deduplication
-- Flagging these records enables separate treatement during exposure sequencing and engagement analysis while 
-- preserving the original interaction information.

-- 3.1 Creating a conflict indicator 
CREATE OR REPLACE VIEW interactions_flagged AS
WITH interaction_counts AS(
	SELECT 
		*,
		COUNT(*) OVER(
			PARTITION BY user_id, video_id, time_ms
		) AS records_per_combination
	FROM
		interactions_standardized
)

SELECT 
	*,
	CASE
	WHEN records_per_combination > 1 
		THEN 1
	ELSE 0
		END AS is_conflicting
FROM
	interaction_counts;
	
-- 3.2 Validating the conflict indicator 

-- Has the conflict indicator correctly classified conflicting and non-conflicting interaction records?

SELECT 
	records_per_combination,
	is_conflicting,
	COUNT(*) AS 
		total_records
FROM
	interactions_flagged
GROUP BY 
	is_conflicting,
	records_per_combination
ORDER BY
	records_per_combination; 

-- The conflict indicator correctly classified all 308 conflicting records and 11,611,671 non-conflicting records.
-- NO classification inconsistencies were identified. 

-- 3.3 Conflict indicator results and analytical decisions

-- Findings
-- The conflict flagging process preserved all 11,611,979 records in the standardized interaction dataset. 
-- 154 conflicting user-video-timestamp combinations were identified, accounting for 308 records. 
-- No inconsistencies were detected betweeen combination counts and assgined conflict indicators. 

-- Analytical decisions
-- Preserve all flagged records for auditing and reproducibility.
-- Retain one record per conflicting combination for exposure sequencing.
-- Resolve conflicts at the attribute level to preserve consistent engagement information.
-- Assign NULL to conflicting attributes where the original value cannot be reliably determined.


-- ===================================================================================================================
-- 4. Resolving conflict interaction records
-- ===================================================================================================================

-- Objective
-- Establish one analytical record per unique combination of user_id, video_id, and time_ms while preserving consistent engagement information.

-- Rationale
-- Previous validation identified 154 confflicting combinations containing 308 records. 
-- Further investigation demonstrated that conflicting combinations can contain a mixture of consistent and inconsistent attribute values.
-- Excluding all engagement attributes from these combinations would result in unnecessary information loss. 
-- Attribute-level conflict resolution preserves agreed -upon values while assigning NULL to disputed attributes.

-- 4.1 Implementing attribute_level_Conflict resolution
SELECT
		user_id,
		video_id, 
		time_ms,
		CASE 
			WHEN COUNT(DISTINCT 
				play_time_ms)= 1
				THEN MAX (play_time_ms)
		ELSE NULL
		END AS play_time_ms,
		CASE
			WHEN COUNT(DISTINCT
				is_like)=1
				THEN MAX (is_like)
		ELSE NULL
		END AS is_like,
		CASE
			WHEN COUNT(DISTINCT
				is_follow)=1
			THEN MAX(is_follow)
		ELSE NULL
		END AS is_follow,
		CASE
			WHEN COUNT(DISTINCT
				long_view)=1
			THEN MAX(long_view)
		ELSE NULL
		END AS long_view
FROM 
	interactions_flagged
WHERE 
	is_conflicting = 1
GROUP BY 
	user_id,
	video_id,
	time_ms

-- The attribute-level conflict resolution test returned 154 distinct user-video-timestamp combinations. 
-- Consistent engagement values were retained, while conflicting values were assigned Null. 

-- 4.2 Validating attribute-level conflict resoltion 