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


-- ====================================================================================================================================
-- 2. Engineering daily creator exposure features
-- ====================================================================================================================================

-- Objective
-- Determine the chronological exposure number of each creator for an individual user within a calendar day.

-- Rationale
-- Multiple videos from the same creaotr may share identical timestamps, making their individual ordering uncertain. 
-- Treating these records as a single exposure occasion prevents artificial inflation of sequential exposure numbers.

-- 2.1 Assigning daily creator exposure numbers

CREATE OR REPLACE VIEW interactions_sequenced AS
SELECT 
	*, 
	DENSE_RANK() OVER( 
	PARTITION BY
	user_id, author_id, interaction_date
	ORDER BY
	time_ms
	)AS daily_creator_exposure_number
	FROM
		interactions_enriched;

-- 2.2 Validating daily creator exposure sequencing 

-- Does the exposure numbering correctly reflect the number of distinct exposure occasions for each user-creator-day combination?

WITH exposure_validation AS(
	SELECT 
		user_id, 
		author_id, 
		interaction_date,
		COUNT(*) AS total_interactions, 
		COUNT (DISTINCT time_ms) AS
		distinct_exposure_occasions, 
		MIN(daily_creator_exposure_number)
		AS minimum_exposure_number, 
		MAX(daily_creator_exposure_number)
		AS maximum_exposure_number
	FROM
		interactions_sequenced
	GROUP BY 
		user_id, 
		author_id, 
		interaction_date
)

SELECT 
	user_id,
	author_id, 
	interaction_date, 
	total_interactions, 
	distinct_exposure_occasions, 
	minimum_exposure_number,
	maximum_exposure_number
FROM 
	exposure_validation
WHERE
	minimum_exposure_number <> 1
	OR 
	maximum_exposure_number <> distinct_exposure_occasions;

-- Validation returned zero inconsistent user-creator-day combinations. 
-- All observed exposure sequences started at 1, and amaximum exposure number matched their respective distinct timstamp counts. 

-- 2.3 Quantifying repeated creator exposure.

-- How frequently are users exposed to the same creator on multiple distinct occasions within a single day?

WITH daily_creator_exposure AS (
	SELECT
		user_id,
		author_id,
		interaction_date, 
		MAX(daily_creator_exposure_number)
		AS total_exposure_occasions
	FROM 
		interactions_sequenced
	GROUP BY
		user_id, 
		author_id, 
		interaction_date
),
exposure_calculation AS(
	SELECT
	COUNT(*) AS
		total_combinations,
	COUNT(*) FILTER(
		WHERE total_exposure_occasions =1
	)AS single_exposure_combinations,
	COUNT(*) FILTER(
		WHERE total_exposure_occasions > 1
	)AS repeated_exposure_combinations, 
	COUNT(DISTINCT user_id) FILTER(
		WHERE total_exposure_occasions > 1
	) As users_with_repeated_exposure,
	COUNT(DISTINCT author_id) FILTER(
		WHERE total_exposure_occasions > 1
	)AS creators_with_repeated_exposure,
	ROUND(
		AVG(total_exposure_occasions),2
	)AS average_daily_exposures,
	MAX(total_exposure_occasions) AS
	 	maximum_daily_exposures,
	MIN(total_exposure_occasions) AS
		minimum_daily_exposures
FROM daily_creator_exposure
)

SELECT
	total_combinations, 
	single_exposure_combinations, 
	repeated_exposure_combinations,
	ROUND (
	repeated_exposure_combinations * 100.0 / 
	NULLIF (total_combinations,0), 2
	)AS repeated_exposure_pct, 
	users_with_repeated_exposure, 
	creators_with_repeated_exposure, 
	average_daily_exposures,
	maximum_daily_exposures, 
	minimum_daily_exposures
FROM
	exposure_calculation;

-- Repeated creator exposure occured in 718,894 (7.04%) of 10,211,778 observed user-creator-day combination. 
-- Repeated exposure affected 998 users and 184,971 creators. 
-- Daily exposure frequency averaged 1.10 occasions per combination, ranging from 1 to 92. 

-- 2.4 Investigatingthe distribution of daily creator exposure frequency

-- How are user-creator-day combinations distributed across different daily exposure frequencies

WITH daily_creator_exposure AS (
	SELECT
		user_id,
		author_id,
		interaction_date, 
		MAX(daily_creator_exposure_number)
		AS total_exposure_occasions
	FROM 
		interactions_sequenced
	GROUP BY
		user_id, 
		author_id, 
		interaction_date
)
SELECT 
	total_exposure_occasions,
	COUNT(*) AS
		total_combinations, 
	COUNT(DISTINCT user_id) AS
		distinct_users, 
	COUNT(DISTINCT author_id) AS
		distinct_creators,
	ROUND(
		COUNT(*) * 100.0/
		SUM(COUNT(*)) OVER(), 2
	)AS combinations_pct
FROM 
	daily_creator_exposure
GROUP BY 
	total_exposure_occasions;

-- Daily creator exposure frequency exhibited a heavily right-skewed distribution.
-- Single-exposure combinations accounted for 92.96% of all observed user-creator-day combinations.
-- Exposure frequencies declined substantially beyond two occassions, with limited observataions at extreme frequencies. 

-- 2.5 Investigating sequential exposure coverage

-- How many distinct exposure occasions, users, and creators contribute to each sequential creator exposure number?

SELECT 
	daily_creator_exposure_number,
	COUNT(*) AS
		total_interaction_records, 
	COUNT(DISTINCT(user_id, author_id, interaction_date, time_ms)) AS
		distinct_exposure_occasions, 
	COUNT(DISTINCT user_id) AS
		distinct_users, 
	COUNT(DISTINCT author_id) AS
		distinct_creators
FROM 
	interactions_sequenced
GROUP BY 
	daily_creator_exposure_number
ORDER BY 
	daily_creator_exposure_number;

-- Sequential exposure coverage decline with increasing exposure numbers. 
-- The second exposure contained 718,894 distinct occasions, while the fifth contained 24,559 occasions across 793 users. 
-- Differences between interaction counts and exposure occasion counts reflect multiple videos sharing identical timestamps within user-creator combinations

-- 2.6 Grouping daily creator exposure numbers

-- Objective
-- Construct exposure groups to support subsequent comparisions for user engagement across repeated creator exposures. 

-- Rationale
-- The number of observations declines substantially at higher exposure numbers. 
-- Grouping less frequent exposure numbers increases the sample size available for comparison while preserving the granularity of early exposures.

CREATE OR REPLACE VIEW interactions_grouped AS
	SELECT
		* ,
	CASE 
		WHEN daily_creator_exposure_number= 1 
			THEN '1'
		WHEN daily_creator_exposure_number= 2
			THEN '2'
		WHEN daily_creator_exposure_number= 3
			THEN '3'
		WHEN daily_creator_exposure_number= 4
			THEN '4'
		WHEN daily_creator_exposure_number= 5
			THEN '5'
		WHEN daily_creator_exposure_number BETWEEN 6 AND 10
			THEN '6-10'
	ELSE '11+'
	END AS daily_creator_exposure_group
	FROM 
		interactions_sequenced;

-- 2.7 Validating daily creator exposure groups

-- Have sequential exposure numbers been  assigned to the intended groups while preserving interaction records and exposure occasions?

SELECT
	daily_creator_exposure_group,
	MIN(daily_creator_exposure_number) AS
	minimum_exposure_number,
	MAX(daily_creator_exposure_number) AS
	maximum_exposure_number, 
	COUNT(*) AS
		total_interaction_records, 
	COUNT(DISTINCT(user_id, author_id, interaction_date, time_ms)) AS
		distinct_exposure_occasions, 
	COUNT(DISTINCT user_id) AS
		distinct_users, 
	COUNT(DISTINCT author_id) AS
		distinct_creators
FROM 
	interactions_grouped
GROUP BY 
	daily_creator_exposure_group
ORDER BY 
	minimum_exposure_number

-- Section 2. Findings

-- 10,211,778 distinct user-creator-day combinations were identified during the observation period. 
-- 718,894 combinations (7.04%) involved repeated creator exposure within the same day.
-- 998 of 1,000 users experienced repeated creator exposure at least once during the observation period.
-- Daily creator exposure frequency ranged from 1 to 92 distinct exposure occasions. 
-- All 11,202,839 interaction records were preserved representing 11,201922 distinct exposure occasions.
-- User and creator coverage declined substantially at higher sequential exposure numbers. 

-- Analytical decisions

-- DENSE_RANK() was used to assign sequential exposure numbers while treating identical timestamps within each user-creator-day combination as one occasion.
-- Exposure numbers were grouped into seven categories (1,2,3,4,5,6-10,11+) to support subsequent engagement comparisons.
-- The original sequential exposure number was retained to support alternative grouping stategies. 
-- Comparisons involving higher exposure groups should account for differences in user and creator composition.


-- ========================================================================================================================================================================
-- 3. Time between consecutive creator exposures
-- ========================================================================================================================================================================

-- Objective
	