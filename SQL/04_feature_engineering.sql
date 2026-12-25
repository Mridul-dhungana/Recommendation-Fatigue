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
	interactions_enriched;

-- Of the 900,566 interactions with missing vieo_duration, 900,558 also recorded zero duration_ms. 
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
-- Calculate the elapsed time between consecutive exposure occasions involving the same user and creator within a single calendar day.

-- Rationale
-- Repeated creator exposure may influence user engagement differently depending on the time between exposures. 
-- Multiple videos from the same creator may share an identical timestamp. Calculating time intervals at the exposure occasion level prevents artificial zero-time gaps.

-- 3.1 Identifying distinct creator exposure occasions

SELECT 
	DISTINCT
		user_id,
		author_id,
		interaction_date,
		time_ms, 
		daily_creator_exposure_number,
		daily_creator_exposure_group
FROM
	interactions_grouped

-- 3.2 Identifying previous creator exposure timestamps and validating it

-- What was the timestamp of the previous exposure occasion involving the same user and creator within the same calendar day?

CREATE OR REPLACE VIEW distinct_exposure_history AS
WITH distinct_exposures AS(	
	SELECT 
		DISTINCT
			user_id,
			author_id,
			interaction_date,
			time_ms, 
			daily_creator_exposure_number,
			daily_creator_exposure_group
	FROM
		interactions_grouped
)
SELECT 
	*, 
LAG (time_ms) OVER(
	PARTITION BY 
		user_id, 
		author_id, 
		interaction_date
	ORDER BY 
		time_ms
	 )AS previous_exposure_time_ms
FROM
	distinct_exposures;



SELECT 
	COUNT (*) AS 
		total_exposure_occasions,
	COUNT(*) FILTER(
	WHERE daily_creator_exposure_number = 1
	)AS first_exposure_occasions,
	COUNT(*) FILTER(
	WHERE daily_creator_exposure_number > 1
	) AS repeated_exposure_occasions,
	COUNT(*) FILTER(
	WHERE daily_creator_exposure_number = 1
	AND previous_exposure_time_ms IS NOT NULL
	)AS invalid_first_exposures,
	COUNT(*) FILTER(
	WHERE daily_creator_exposure_number > 1
	AND previous_exposure_time_ms IS NULL
	)AS invalid_repeated_exposures,
	COUNT(*) FILTER(
	WHERE previous_exposure_time_ms >= time_ms
	)AS invalid_chronological_order
FROM
	distinct_exposure_history;

-- Findings

-- 11,201,922 distinct exposure occasions were identified, comprising 10,211,778 first exposures and 990,144 repeated exposures.
-- All first exposures contained NULL previous exposure timestamps as expected.
-- All repeated exposures contained a preceding timestamp strictly earlier than the current exposure timestamp. 
-- No chronological inconsistencies were identified. 

-- 3.3 Calculating  elapsed time between consecutive creator exposures.

-- How much time has elapsed since the previous exposure to the same creator within the same calendar day

SELECT 
	*,
	(time_ms - previous_exposure_time_ms)
	AS exposure_gap_ms,
	(time_ms - previous_exposure_time_ms)/1000.0
	AS exposure_gap_seconds, 
	(time_ms - previous_exposure_time_ms)/60000.0
	AS exposure_gap_minutes
FROM
	distinct_exposure_history;

-- Analytical decision

-- Exposure intervals were calculated in milliseconds, seconds, and minutes to support subsequent analysis.
-- First exposure occasions retain NULL intervals because no preceding exposure exists within the same calendar day.
-- Fractional precision was preserved to avoid information loss during subsequent interval classification and analysis. 

-- 3.4 Investigating the distribution of exposure intervals

-- How are time intervals betweeen consecutive creator exposures distributed within the same calendar day?
-- Understanding the distribution of exposure intervals will inform the selection of meaningful interval groups for subsequent engagement analysis

-- Rationale
-- Exceptionally long exposure intervals may invluence the arithmetic mean. 
-- Both the mean and median are calculated to assess central tendency, while percentiles provide additional insight into the distribution and 
--   potential skewness of exposure intervals 

-- SQL Implementations

WITH exposure_intervals AS(
	SELECT 
		*,
		(time_ms - previous_exposure_time_ms)
		AS exposure_gap_ms,
		(time_ms - previous_exposure_time_ms)/1000.0
		AS exposure_gap_seconds, 
		(time_ms - previous_exposure_time_ms)/60000.0
		AS exposure_gap_minutes
	FROM
		distinct_exposure_history
)
SELECT
	COUNT(exposure_gap_minutes) AS
		total_measurable_intervals,
	MIN(exposure_gap_minutes) AS
		minimum_gap_minutes,
	MIN(exposure_gap_ms) AS
		minimum_gap_ms,
	AVG (exposure_gap_minutes) AS
		average_gap_minutes,
	PERCENTILE_CONT (0.25)
		WITHIN GROUP (
			ORDER BY exposure_gap_minutes
		) AS p25_gap_minutes,
	PERCENTILE_CONT (0.50)
		WITHIN GROUP (
			ORDER BY exposure_gap_minutes
		) AS median_gap_minutes,
	PERCENTILE_CONT (0.75)
		WITHIN GROUP (
			ORDER BY exposure_gap_minutes
		) AS p75_gap_minutes,
	PERCENTILE_CONT (0.90)
		WITHIN GROUP (
			ORDER BY exposure_gap_minutes
		) AS p90_gap_minutes,
	PERCENTILE_CONT (0.95)
		WITHIN GROUP (
			ORDER BY exposure_gap_minutes
		) AS p95_gap_minutes,
		MAX(exposure_gap_minutes) / 60.0 AS 
		maximum_gap_hours
FROM
	exposure_intervals

-- Findings

-- A total of 990,144 measurable exposure intervals were identified.
-- Exposure intervals ranged from 1 millisecond to approximately 23 hours and 57 minute.
-- The mean exposure interval was 242.67 minutes, compared witha median of 133.10 minutes. 
-- Approximately 25% of repeated exposures occured within 30.97 minutes,while 75% occured within 368.07 minutes. 
-- The substantial difference between the mean and the median, together with the extended upper tail, indicates a right-skewed distribution

-- Analytical decision
-- The median was selected as the primary measure of typical exposure spacing due to its lower sensitivity to exceptionally long exposure intervals. 
-- Observed percentiles will inform the constriction of exposure interval groups for subsequent analysis. 

-- 3.4.1 Investigating exceptionally short exposure intervals

-- How frequently do consecutive creator exposures occur within exceptionally short time intervals?

WITH short_exposure_intervals AS(
	SELECT
		*,
		(time_ms - previous_exposure_time_ms)
			AS exposure_gap_ms
	FROM
		distinct_exposure_history
),
exposure_calc AS (
	SELECT 
		COUNT(exposure_gap_ms) AS total_number,
		COUNT(*) FILTER(
		WHERE exposure_gap_ms < 1000
		)AS below_1_second,
		COUNT(*) FILTER(
		WHERE exposure_gap_ms < 5000
		)AS below_5_second,
		COUNT(*) FILTER(
		WHERE exposure_gap_ms < 10000
		)AS below_10_second,
		COUNT(*) FILTER(
		WHERE exposure_gap_ms < 30000
		)AS below_30_second,
		COUNT(*) FILTER(
		WHERE exposure_gap_ms < 60000
		)AS below_1_minute,
		COUNT(*) FILTER(
		WHERE exposure_gap_ms < 300000
		)AS below_5_minute
	FROM 
		short_exposure_intervals
)
	
	SELECT 
		below_1_second,
		ROUND(
			below_1_second * 100.0 / 
				NULLIF(total_number,0), 2
			)AS below_1_second_pct,
		below_5_second,
		ROUND(
			below_5_second * 100.0 / 
				NULLIF(total_number,0), 2
			)AS below_5_second_pct,
		below_10_second,
		ROUND(
			below_10_second * 100.0 / 
				NULLIF(total_number,0), 2
			)AS below_10_second_pct,
		below_30_second,
		ROUND(
			below_30_second * 100.0 / 
				NULLIF(total_number,0), 2
			)AS below_30_second_pct,
		below_1_minute,
		ROUND(
			below_1_minute * 100.0 / 
				NULLIF(total_number,0), 2
			)AS below_1_minute_pct,
		below_5_minute,
		ROUND(
			below_5_minute * 100.0 / 
				NULLIF(total_number,0), 2
			)AS below_5_minute_pct
	FROM
		exposure_calc;

-- Findings

-- Of the 990,144 measurable exposure intervals, 1,078 (0.11%) occured less than one second apart. 
-- 13,282 intervals (1.34% occurred less than one minute apart.
-- 38,785 intervals (3.92%) occurred less than five minutes apartm.
-- Exceptionally short exposure intervals represented a relatively small proportion of repeated exposures. 

-- Analytical decision

-- All positive exposure intervals were retained due to insufficient evidencen that exceptionally short intervals represent erroneous observations. 
-- The original exposure intervals were preserved to support subsequent sensitivity analysis. 


-- 3.5 Grouping exposure intervals

-- Objective
-- Categorise elapsed time between consecutive creator exposures to investigate the relationship between exposure spacing and user engagement.

-- Rationale
-- Exposure intervals demonstrated a right-sjewed distribution, with a median of 133.10 minutes and a mean of 242.67 minutes.
-- Interval boundaries were informed by the observed distribution, percentile values and the prevalence of exceptionally short exposure intervals. 
-- First exposures are classified seperately because they have no preceding exposure within the same day. 

CREATE OR REPLACE VIEW creator_exposure_grouped_intervals AS
WITH exposure_intervals AS(
	SELECT 
		*,
		(time_ms - previous_exposure_time_ms)
		AS exposure_gap_ms,
		(time_ms - previous_exposure_time_ms)/1000.0
		AS exposure_gap_seconds, 
		(time_ms - previous_exposure_time_ms)/60000.0
		AS exposure_gap_minutes
	FROM
		distinct_exposure_history
),
grouped_exposure_intervals AS(
	SELECT 
		*,
	CASE
		WHEN exposure_gap_minutes IS NULL
			THEN 'first_exposure'

		WHEN exposure_gap_minutes < 5
			THEN 'Under_5_minutes'

		WHEN exposure_gap_minutes < 30
			THEN '5-30_minutes'

		WHEN exposure_gap_minutes < 120
			THEN '30mins_2_hours'

		WHEN exposure_gap_minutes < 360
			THEN '2-6hours'

		WHEN exposure_gap_minutes < 720
			THEN '6-12hours'

		ELSE '12+ hours'

		END AS exposure_interval_group
	FROM
		exposure_intervals
)
SELECT 
	*
FROM
	grouped_exposure_intervals;

-- 3.5.1 Validating exposure interval groups 

-- Have exposure intervals been assigned to the intended categories while preserving exposure occasions and maintaining appropriate interval boundaries?

SELECT 
	exposure_interval_group, 
	COUNT(*) AS
		Total_exposure_occasions,
	ROUND(
		COUNT(exposure_gap_minutes) * 100.0/ 
		NULLIF(
			SUM(COUNT(exposure_gap_minutes)) OVER(),0
		),2
	)AS exposure_interval_pct,
	MIN(exposure_gap_minutes) AS
		minimum_interval,
	MAX(exposure_gap_minutes) AS
		maximum_interval,
	AVG(exposure_gap_minutes) AS
		average_interval,
	COUNT(DISTINCT user_id) AS
		distinct_users,
	COUNT(DISTINCT author_id) AS
		distinct_creators
FROM
	creator_exposure_grouped_intervals
GROUP BY 
	exposure_interval_group
ORDER BY 
	MIN(exposure_gap_minutes) NULLS FIRST;

-- Findings

-- All 11,201,922 exposure occasions were preserved acrosss seven mutually exclusive exposure categories. 
-- 10,211,778 first exposure occasions reatined NULL exposure intervals. 
-- All 990,144 repeated exposure occasions were assigned to the intended exposure interval groups. 
-- The 2-6 hour interval group contained the largest number of repeated exposure occasions, accounting for 26.61% of measurable intervals.
-- Although intervals below five minutes represented only 3.92% of measurable intervals, they involved 874 distinct users. 
-- All interval groups satisfied their intended minimum and maximum boundaries.


-- Analytical decision

-- All seven exposure interval categories were retained for subsequent engagement analysis.
-- Original continuous exposure intervals were preserved to support alternative grouping strategies and sensitive analysis. 


-- 3.6 Integrating exposure intervals into the intercation-level analytical dataset

-- Objective

-- Associate each interaction record with its corresponding exposure interval features.

-- Rationale
-- Exposure intervals were calculated at the distinct exposure occasion level to prevent artificial zero-time gaps arising from identical timestamps.
-- Integrating these features back into the interaction dataset enables subsequent analysis of exposure frequency,exposure spacing and user engagement while preserving individual interaction records

-- Implementation

CREATE OR REPLACE VIEW interactions_with_exposure_features AS
SELECT 
	i.*,
	e.previous_exposure_time_ms,
	e.exposure_gap_ms,
	e.exposure_gap_seconds,
	e.exposure_gap_minutes,
	e.exposure_interval_group
FROM
	interactions_grouped as i
LEFT JOIN
	creator_exposure_grouped_intervals as e
ON
	i.user_id= e.user_id
AND 
	i.author_id= e.author_id
AND
	i. interaction_date= e.interaction_date
AND
	i.time_ms= e.time_ms;


-- 3.7 Validating the integrated analytical dataset

-- Has the integration of exposure interval features preserved interaction uniqueness, user coverage and exposure occasions while correctly associating each 
--	 interaction with its corresponding exposure interval?

SELECT 
	COUNT(*) AS
		total_interaction_records,
	COUNT(DISTINCT(user_id,video_id,time_ms)) AS
		distinct_user_video_timestamp_combinations,
	COUNT (DISTINCT (user_id,author_id,interaction_date,time_ms)) AS
		distinct_exposure_occasions, 
	COUNT( DISTINCT user_id	) AS
		distinct_users, 
	COUNT(DISTINCT author_id) AS
		distinct_creators, 
	COUNT(DISTINCT exposure_interval_group ) AS
		distinct_exposure_interval_groups,
	COUNT(*) FILTER(
		WHERE exposure_interval_group IS NULL
	)AS missing_exposure_interval_groups,
	COUNT(*) FILTER(
		WHERE daily_creator_exposure_number = 1
		AND exposure_gap_ms IS NOT NULL
	) AS first_exposure_with_non_null_gaps,
	COUNT(*) FILTER(
		WHERE daily_creator_exposure_number > 1
		AND exposure_gap_ms IS NULL
	) AS repeated_exposures_with_NULL_gaps,
	COUNT(*) FILTER(
		WHERE exposure_gap_ms <=0 
	)AS zero_or_negative_exposure_gaps
FROM 
	interactions_with_exposure_features;

-- Findings

-- The integration of exposure itnerval features preserved all 11,202,839 unique interaction records, representing 11,201,922 distinct exposure occasions. 
-- User and creator coverage remained unchanged at 1000 ussers and 1,373,536 creators. 
-- All interactions were assigned to one of the seven defined exposure interval categories.
-- All first exposures reatined NULL exposure gaps, while all repeated exposures contained strictly positive exposure gaps.
-- No missing exposure interval classifications or chronological inconsistencies were identified.

