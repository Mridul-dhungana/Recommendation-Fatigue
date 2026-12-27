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
-- Multiple videos from the same creator may share identical timestamps, making their individual ordering uncertain. 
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
	minimum_exposure_number;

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
	interactions_grouped;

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
	exposure_intervals;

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

-- ================================================================================================================================================================
-- 4. Engineering user engagement features
-- ================================================================================================================================================================

-- Objective
-- Construct and evaluate user engagement features to investigate the relationship between repeated creator exposure and subsequent user engagement. 

-- Rationale
-- User engagement is multidimensional and maybe reflected through viewing behavious, explicit interactions and negative feeback.
-- Evaluating multiple engagement indicators enables investigation of whether different forms of engagement exhibit different patterns across exposure frequencies and exposure intervals

-- 4.1 Assessing engagement indicator completeness

-- Are engagement indicators sufficiently complete following duplicate removal, conflict resolution, and exposure feature integration?

-- Rationale
-- Conflicting interaction attributes were previously assigned NULL values during data cleanin. 
-- Assessing indicator completeness establishes the appropriate denominator for each engagement metric.

SELECT 
	COUNT(*) AS
		total_interaction_records, 
	COUNT(*) FILTER (
	WHERE is_click IS NULL
	) AS missing_click_indicators,
	COUNT(*) FILTER (
	WHERE is_like IS NULL
	) AS missing_like_indicators,
	COUNT(*) FILTER (
	WHERE is_follow IS NULL
	)AS missing_follow_indicators,
	COUNT(*) FILTER(
	WHERE is_comment IS NULL
	)AS missing_comment_indicators,
	COUNT (*) FILTER(
	WHERE is_forward IS NULL
	) AS missing_forward_indicators,
	COUNT(*) FILTER (
	WHERE is_hate IS NULL
	)AS missing_hate_indicators,
	COUNT(*) FILTER (
	WHERE long_view IS NULL
	) AS missing_long_view_indicators,
	COUNT(*) FILTER (
	WHERE is_profile_enter IS NULL
	) AS missing_profile_entry_indicators,
	COUNT(*) FILTER (
	WHERE play_time_ms IS NULL
	)AS missing_playback_time,
	COUNT(*) FILTER (
	WHERE duration_ms IS NULL
	)AS missing_video_duration,
	COUNT(*) FILTER (
	WHERE profile_stay_time IS NULL
	)AS missing_profile_stay_time,
	COUNT(*) FILTER (
	WHERE comment_stay_time IS NULL
	) AS missing_comment_stay_time
FROM 
	interactions_with_exposure_features;

-- Findings

-- All 12 engagement-related attributes were assessed across 11,202,839 interaction records.
-- A total of 210 missing attribute values were identified across the evaluated engagement-related columns. 
-- Playback time exhibited the highest missing count, with 119 missing values
-- Comment and negative feedback indicators, video duration and profile stay time contained no NULL values.
-- All evaluated attributes demonstrated completeness exceeding 99.99%.

-- Analytical decisions

-- All interaction records were retained for subsequent engagement analysis.
-- Engagement rates will be calculated using metric-specific non-NULL denominators.
-- Missing engagement attributes will remain NULL without imputation. 
-- Watch-time ratio calculations will require positive video duration and non-Null playback time.

-- 4.2 Investigating baseline engagement rates

-- What proportion of observed interactions resulted in each measurable engagement outcome?

-- Rationale
-- Establishing baseline engagement rates provides a reference for subsequent comparisons across creator exposure frequencies and exposure intervals.
-- Each engagement rate is calculated using its respective non-NULL observations

-- As these engagement metrics have binary values, we can calculate the percentage using its AVG. 

SELECT 
	ROUND(
		AVG(is_click) * 100.0, 4
	)AS click_rate_pct,
	ROUND(
		AVG(is_like) * 100.0 , 4
	)AS like_rate_pct,
	ROUND(	
		AVG(is_follow) * 100.0, 4
	)AS follow_rate_pct,
	ROUND(
		AVG(is_comment) * 100.0 , 4
	)AS comment_rate_pct,
	ROUND(
		AVG(is_forward) * 100.0, 4
	)AS forward_rate_pct,
	ROUND(
		AVG(is_hate) * 100.0 , 4
	)AS negative_feedback_rate_pct,
	ROUND(
		AVG(long_view) * 100.0 ,4
	) AS long_view_rate_pct,
	ROUND(
		AVG(is_profile_enter) * 100.0, 4
	)AS profile_entry_rate_pct
FROM
	interactions_with_exposure_features;

-- Findings

-- Clicks and long views were the most frequently observed engagement outcomes, with baseline rates of 37.9971% and 26.3695%, respectively.
-- Profile entry and like rates were 1.7896% and 1.5629%, respectively. 
-- Comments, follows, fowards occurred less frequently, with baseline rates or 0.2662%, 0.0979%, and 0.787% respectively. 
-- Negative feedback was recorded in 0.0953% of valid interaction records. 

-- Analytical implications

-- Click and long-view rates will be considered as candidate primary engagement metrics due to their relatively high observed frequencies.
-- Less frequent engagement outcomes will be retained for supplementary analysis, subject to sufficient observations within each exposure group. 
-- Baseline engagement rates will serve as descriptive reference points for subsequent comparisons. 

-- 4.3 Investigating viewing time and video duration

-- Analytical question
-- What is the relationship between recorded playback time and video duration for analytical dataset?

-- Rationale
-- Constructing a reliable watch-time ration requires identifying missing playback values, zero-duration records, and instances where recorded playback time exceeds video duration.
-- Understanding the prevalence of these conditions will inform the construction and treatment of subsequent viewing engagement features. 

-- 4.3.1 Assessing watch-time ration eligibility

-- What proportion of interaction records contain sufficient information to calculate a valid watch-time ratio?

WITH watch_time_eligibility AS(
	SELECT
		COUNT(*) AS 
			total_interaction_records,
		COUNT(*) FILTER(
		WHERE play_time_ms IS NULL
		)AS missing_playback_time, 
		COUNT(*) FILTER(
		WHERE duration_ms IS NULL
		) AS missing_video_duration,
		COUNT(*) FILTER(
		WHERE play_time_ms=0
		)AS zero_playback_time,
		COUNT(*) FILTER(
		WHERE duration_ms=0
		)AS zero_video_duration,
		COUNT(*) FILTER(
		WHERE play_time_ms < 0
		)AS negative_playback_time,
		COUNT(*) FILTER(
		WHERE duration_ms < 0
		)AS negative_video_duration, 
		COUNT(*) FILTER(
		WHERE play_time_ms >=0 
			AND duration_ms >0 
		) AS eligible_interactions,
		COUNT(*) FILTER (
	    WHERE play_time_ms IS NULL
	    AND duration_ms = 0
		) AS missing_playback_and_zero_duration
	FROM
		interactions_with_exposure_features
)

SELECT 
	*,
	(total_interaction_records - eligible_interactions) AS
		ineligible_interactions, 
	ROUND(
		eligible_interactions * 100.0 / 
			NULLIF (total_interaction_records, 0),2 
	)AS eligibility_pct
FROM 
	watch_time_eligibility;

-- Fidings

-- Of the 11,202,839 interaction records, 10,301,847 (91.96%) were eligible for watch-time ratio calculation.
-- 900,992 interactions(8.04%) were ineligible due to zero video duration, missing playback time, or both.
-- Zero video duration was identified in 900,876 records, while 119 records contained missing playback time. 
-- No negative playback time, negative video duration or missing duration_ms values were identified.
-- 2,259,979 interactions recorded zero playback time. 
-- Three interactions contained both mjissing playback time and zero video duration.

-- Analytical decisions

-- Watch-time ratios will be calculated exclusively for interactions with non-negative playback time and positive video duration.
-- Zero playback time will be retained for interactions with valid video duration to avoid inflating average watch-time rations. 
-- Ineligible interactions will remain available for other engagement and exposure analyses. 


-- 4.3.2 Investigating playback relative to video duration

-- How are eligible interactions distributed according to playback time relative to video duration?

-- Rationale

-- Understanding the prevalence of playback exceeding video duration will inform the construction and treatment of watch-time ratio features. 

WITH playback_classification AS(
	SELECT 
		CASE
			WHEN play_time_ms = 0
			THEN 'zero_playback'
			
			WHEN play_time_ms < duration_ms
			THEN 'partial_playback'
			
			WHEN play_time_ms = duration_ms
			THEN 'equal_to_duration'

		ELSE 'exceeds_duration'
	END 
	  AS playback_category
	FROM
		interactions_with_exposure_features
	WHERE 
		play_time_ms >=0
	AND
		duration_ms > 0
)
	
SELECT 
	playback_category,
	COUNT(*) AS
		total_interactions, 
	ROUND(
		COUNT(*) * 100.0 /
		NULLIF(SUM(COUNT(*)) OVER(),0),2
	)AS interactions_pct
FROM
	playback_classification
GROUP BY 
	playback_category
ORDER BY
	total_interactions DESC;

-- Findings

-- All 10,301,847 eligible interactions were classififed into four mutually exclusive playback categories.
-- Partial playback represented the largest category, accounting for 64.02% of eligible interactions. 
-- Zero playback accounted for 19.43% of eligible interactions.
-- Playback exceeded video duration in 1,705,120 interactions, representing 16.55% of eligible records. 
-- Only 198 interactions recorded playback time  exactly equal to video duration. 
-- Playback exceeding video duration may reflect repeated viewing, automatic looping or underlying logging behaviour.  
--		The available data cannot establish the precise cause.

-- Analytical decisions

-- Interactions with playback exceeding video duration will be retained.
-- Both uncapped and capped watch-time rations will be constructed to support comparative analysis.
-- Exact equality between playback time and video duration will not be used as the sole indicator of completion. 


-- 4.4 Engineering watch-time ratio features

-- Objective 

-- Construct continuous viewing engagement features to measure recorded playback time relative to video duration.

-- Rationale

-- Binary engagement indicators provide limited information about the extent of viewing engagement.
-- Watch-time ratios provide a continuous measure of playback relative to video duration, allowing comparisons acrosss videos of different lengths.
-- Previous analysis identified that 16.55% of eligible interactions recorded playback exceeding video duration.
-- Both uncapped and capped watch-time ratios will be constructed to preserve original playback behaviour while supporting sensitivity analysis.

-- Analytical decisions

-- All interaction records will be retained to preserve exposure sequencing and other engagement indicators. 
-- Watch-time ratios will be calculate exclusively for interactions with non-negative playback time and positive video duration.
-- Ineligible interactions will receive NULL watch-time ratios.
-- Zero playback time will be retained as a valid engagement observation when video duration is positive. 

CREATE OR REPLACE VIEW interactions_with_engagement_features AS
WITH watch_time_features AS(
	SELECT
		*,
		CASE
			WHEN play_time_ms >= 0
				AND duration_ms  > 0
				THEN 1
			ELSE 0
		END AS watch_time_eligible,
		
		CASE
			WHEN play_time_ms >= 0
				AND duration_ms > 0
				THEN play_time_ms * 1.0 / duration_ms
			ELSE NULL
		END AS watch_time_ratio
	FROM 
		interactions_with_exposure_features		
)

SELECT
	*,
	CASE
		WHEN watch_time_eligible = 1
			THEN LEAST(watch_time_ratio, 1.0)
		ELSE NULL
	END AS watch_time_ratio_capped,

	CASE
		WHEN  watch_time_eligible= 0
			THEN NULL 
		WHEN watch_time_ratio > 1
			THEN 1
		ELSE 0
	END AS is_excess_playback

FROM
	watch_time_features;


-- 4.4.2 Validating watch-time engagement features

-- Have watch-time engagement features been constructed consistently with the established eligibility criteria while preserving interaction records and maintaining valid ratio boundaries?

SELECT 
	COUNT(*) AS
		total_interaction_records,
	COUNT(*) FILTER(
		WHERE watch_time_eligible = 1
	)AS eligible_interactions, 
	COUNT(*) FILTER(
		WHERE watch_time_eligible = 0
	)AS ineligible_interactions,
	COUNT(*) FILTER(
		WHERE is_excess_playback = 1
	) AS excess_playback,
	COUNT(*) FILTER(
		WHERE is_excess_playback = 0
	)AS non_excess_playback,
	COUNT(*) FILTER(
		WHERE is_excess_playback IS NULL
	) AS missing_excess_playback_indicators,
	COUNT(*) FILTER (
		WHERE watch_time_ratio < 0
	)AS negative_ratios, 
	COUNT(*) FILTER(
		WHERE watch_time_ratio_capped > 1
	)AS capped_ratios_exceeding_1,
	COUNT (*) FILTER(
		WHERE watch_time_ratio_capped > watch_time_ratio
	) AS capped_ratio_exceeding_original,
	COUNT(*) FILTER(
		WHERE watch_time_ratio <= 1
			AND watch_time_ratio_capped
				IS DISTINCT FROM  watch_time_ratio
	)AS incorrectly_modified_ratios,
	COUNT(*) FILTER(
		WHERE watch_time_eligible = 1
			AND watch_time_ratio IS NULL
	)AS eligible_records_with_missing_ratios, 
	COUNT(*) FILTER(
		WHERE watch_time_eligible = 0
			AND watch_time_ratio IS NOT NULL
	) AS ineligible_records_with_populated_ratios
FROM
	interactions_with_engagement_features;
	
-- Validating Findings

-- All 11,202839 interaction records were retained. 
-- 10,301,847 interactions were eligible for watch-time ratio calculations, while 900,992 were ineligible.
-- 1,705,120 eligible interactions exhibited playback exceeding the recorded viddeo duraation.
-- No negative watch-time ratios identified. 
-- No capped watch-time ratios exceeded 1 or their corresponding original ratios.
-- Original watch-time rations at or below 1 remained unchanged following capping.
-- All eligible interactions contained watch-time ratios, while ineligible interactions retained NULL ratios.
-- The number of NULL excess playback indicators matched the number of ineligible interactions. 


-- 4.5 Investigating the distribution of watch-time ratios

-- How does capping watch-time ratios at 1 affect their distribution and measures of central tendency?

-- Analytical Rationale

-- Approximately 16.55% of eligible interactions exhibited playback exceeding the recorded video duration. 
-- Comparing the distributions of capped and uncapped watch-time ratios will help assess the influence of excess playback on aggregate engagement metrics. 

WITH watch_time_distribution AS(
	SELECT 
		COUNT(*) AS 
			total_eligible_interactions,
		MIN (watch_time_ratio) AS
			minimum_watch_time_ratio,
		MIN	(watch_time_ratio_capped) AS
			minimum_watch_time_ratio_capped,
		ROUND(	
		AVG(watch_time_ratio), 4
		)AS average_watch_time_ratio, 
		ROUND(
		AVG(watch_time_ratio_capped),4
		) AS average_watch_time_ratio_capped,
		MAX (watch_time_ratio) AS
			maximum_watch_time_ratio,
		MAX	(watch_time_ratio_capped) AS
			maximum_watch_time_ratio_capped,
		PERCENTILE_CONT(
			ARRAY[0.25,0.50,0.75,0.90,0.95,0.99]
		) WITHIN GROUP(
			ORDER BY watch_time_ratio
		)AS uncapped_percentiles,

		PERCENTILE_CONT(
			ARRAY[0.25,0.50,0.75,0.90,0.95,0.99]
		) WITHIN GROUP (
			ORDER BY watch_time_ratio_capped
		) As capped_percentiles
	FROM
		interactions_with_engagement_features
	WHERE
		watch_time_eligible = 1
)
	
SELECT 
	total_eligible_interactions, 
	minimum_watch_time_ratio,
	minimum_watch_time_ratio_capped,
	maximum_watch_time_ratio,
	maximum_watch_time_ratio_capped,
	average_watch_time_ratio,
	average_watch_time_ratio_capped,
	ROUND(
		uncapped_percentiles[1]:: NUMERIC, 4
	)AS p25_uncapped,
	ROUND(
		capped_percentiles[1]:: NUMERIC, 4
	)AS p25_capped,
	
	ROUND(
		uncapped_percentiles[2]:: NUMERIC, 4
	)AS median_uncapped,
	ROUND(
		capped_percentiles[2]:: NUMERIC, 4
	)AS median_capped,
	
	ROUND(
		uncapped_percentiles[3]:: NUMERIC, 4
	)AS p75_uncapped,
	ROUND(
		capped_percentiles[3]:: NUMERIC, 4
	)AS p75_capped,
	
	ROUND(
		uncapped_percentiles[4]:: NUMERIC, 4
	)AS p90_uncapped,
	ROUND(
		capped_percentiles[4]:: NUMERIC, 4
	)AS p90_capped,
	
	ROUND(
		uncapped_percentiles[5]:: NUMERIC, 4
	)AS p95_uncapped,
	ROUND(
		capped_percentiles[5]:: NUMERIC, 4
	)AS p95_capped,

	ROUND(
		uncapped_percentiles[6]:: NUMERIC, 4
	)AS p99_uncapped,
	ROUND(
		capped_percentiles[6]:: NUMERIC, 4
	)AS p99_capped

FROM
	watch_time_distribution;

-- Findings

-- A total of 10,301,847 eligible interactions were included in the watch-time ratio distribution analysis.
-- Uncapped watch-time ratios exhibited a right-skewed distribution, with a mean of approxitely 42.22% and a median of 11.24%.
-- The 90th, 95th. and 99th percentiles reached 110.83%, 152.79%, and 313.20%, respectively. 
-- The maximum observed watch-time ratio reached approximately 130.74 times the recorded video duration, including extreme excess playback.
-- Capping watch-time ratios at 1 reduced the mean from 42.22% to 32.09%, representing a reduction of 10.13 percentage points.
-- The 25th, 50th  and 75th percentiles remained unchanged following capping.
-- The distribution remained right-skewed even after capping, with the mean continuing to exceed the median considerably.

-- 4.5.1  Investigating extreme watch-time ratios

-- Are extreme watch-time ratios associated with unusally short video durations, prolonged playback time or a combination of both?

SELECT
	user_id,
	video_id,
	author_id,
	duration_ms, 
	play_time_ms,
	watch_time_ratio,
	watch_time_ratio_capped,
	is_excess_playback
FROM 
	interactions_with_engagement_features
WHERE
	watch_time_eligible = 1
ORDER BY 
	watch_time_ratio DESC
LIMIT 20;
	

-- Findings

-- The 20 highest watch-time ratios were associated with videos ranging from approximately 3.54 seconds to 8.79 seconds in duration. 
-- Recorded playback time ranged from approximately 2.86 to 14.79 minutes.
-- Watch-time rations ranged from 93.58 to 130.74 times the recorded video duration.
-- All 20 observations involved video shorter than 10 seconds. 
-- These findings indicate that the most extreme watch-time ratios resulted from a combination of short video duration and prolonged playback.
-- The underlying causes of prolonged playback cannot be established from the available data. 

-- Analytical Decision

-- Extreme watch-time ratios will be retained becuase the available evidence is insufficient to classify these observation as erroneous records.
-- The capped watch-time ratio will serve as the primary duration-normalized engagement metric to limit the influence of excess playback.
-- Both mean and median capped watch-time ratios will be reported during subsequent analyses.
-- Uncapped watch-time ratios will be retained for sensitivity analysis.
-- Excess playback will be examined seperately as a supplementary engagement indicator. 


-- 4.6 Selection and Classification of Engagment Metric 

-- Which engagement metrics are most appropriate for evaluating changes in user engagement associated with repeated creator exposure?

-- Analytical Rationale

-- User engagement is multidimensional and encompasses initial interest, sustained viwing, explicit interactions and negative feedback.
-- Engagement metrics are classified according to their analytical relevance, observed frequence, data availability and interpretability.
-- This classification establishes a consistent analytical framework for subsequent comparisons acorss creator exposure frequencies and intervals.


-- 4.6.1 Assessing engagement event availability across creator exposure groups.

-- Are sufficient engagement events available across daily creator exposure groups to support meaningful comparisons of engagement metrics?

SELECT
	daily_creator_exposure_group,
	COUNT(*) AS
		total_interactions,
	COUNT(DISTINCT user_id) AS
		distinct_users,
	COUNT(DISTINCT author_id) AS
		distinct_creators,
	SUM(is_click) AS
		total_clicks,
	SUM(long_view) AS
		total_long_views,
	SUM(is_like) AS
		total_likes,
	SUM(is_follow) AS
		total_follows,
	SUM(is_comment) AS
		total_comments,
	SUM(is_forward) AS
		total_forwards,
	SUM(is_hate) AS
		total_negative_feedback,
	SUM(is_profile_enter) AS
		total_profile_entries,
	SUM(watch_time_eligible) AS
		eligible_watch_time_interactions,
	SUM(is_excess_playback) AS
		total_excess_playback
FROM
	interactions_with_engagement_features
GROUP BY 
	daily_creator_exposure_group
ORDER BY
	MIN(daily_creator_exposure_number);

-- Findings

-- Interaction volumes and distinct user and creator coverage generally decreased across higher daily creator exposure groups.
-- Clicks and long views remained relatively frequent across all exposure groups, including the highest exposure group.
-- The 11+ exposure group contained 1,662 clicks, 1,067 long views and 5,149 interactions eligible for watch-time ratio calculations. 
-- Explicit engagement events became increasingly sparse at higher exposure frequencies.
-- The 11+ exposure group contained only 5 follows, 7 comments and 1 forward, limiting the reliability of comparisons involving these metrics.
-- Negative feedback remained observable acorss all exposure groups, although event counts were limited at higher exposure frequencies. 
-- Watch-time eligibility varied across exposure groups, requiring consideration of metric-specific denominators during subsequent analysis.

-- 4.6.2 Selection of engagement metrics

-- Analytical Decision

-- Primary engagement metrics were selected based on their relevance to the research question, interpretability and availability across exposure frequency groups.

-- Primary engagement metrics
-- 		Click rate
--		Long-view rate
--		Mean capped watch-time ratio
-- 		Median capped watch-time ratio

-- Secondary engagement metrics
--		Negative feeback rate
-- 		Like rate
-- 		Profile entry rate

-- Supplementary engagement metrics
--		Follow rate
--		Comment rate
--		Forward rate
--		Excess playback rate

-- Uncapped watch-time ratios will be retained for sensitivity analysis.

-- Engagement metrics with limited event counts will be interpreted cautiously, particularly at higher exposure frequencies. 


-- 4.7 Assessing Engagement Metrics Across Recommendation Surfaces

-- Analytical Rationale
-- Differences in content presentation and interaction mechanisms across application surfaces may influence observed engagement behaviour.
-- Understanding these differences is necessary to assess whether engagement metrics are comparable across recommendation surfaces and to identify
--	 potential confounding factors in the relationship between creator exposure frequency and engagement.

-- 4.7.1 Distribution of interactions across recommendation surfaces

-- How are interaction records, users, creators, and watch-time eligible observations distributed across different application surfaces?

SELECT 
	tab,
	COUNT(*) AS 
		total_interactions,
	ROUND(
		COUNT(*) * 100.0 / 
		SUM(COUNT(*)) OVER() , 2
	)AS interaction_share_pct,
	COUNT(DISTINCT user_id) AS
		distinct_users,
	COUNT(DISTINCT author_id) AS
		distinct_creators,
	COUNT(DISTINCT video_id) AS
		distinct_videos,
	SUM(watch_time_eligible) AS
		eligible_interactions,
	ROUND(
	AVG(watch_time_eligible) * 100.0,2
	)AS watch_time_eligibility_pct
FROM
	interactions_with_engagement_features
GROUP BY 
	tab
ORDER BY 
	total_interactions DESC;

-- Findings

-- Fifteen distinct non-NULL recommendation surface identifiers were observed across the dataset. 
-- Interaction volumnes were heavily concentrated with small number of recommendation surfaces. 
-- Tabs 1 and 0 collectively accounted for 87.17% of all interaction records.
-- Tabs 1,0 and 4 collectively amounted for approximately 94.88% of all interaction records.
-- Distinct user coverage varied considerably across recommendation surfaces. 
-- Tab 2 contained 387,452 interactions from 170 users, whereas Tab 6 contained 89,441 interactions from 831 users.
-- Watch-time eligibility differed across the three dominant recommendation surfaces, ranging from 87.17% on Tab 0 to 97.43% on Tab 4. 
-- One interaction record contained a missing recommendation surface identifier, requiring further investigation into its origin. 

-- 4.7.1.1 Investigating Missing Recommendation Surface Identifiers

-- Did the missing recommendation surface identifier originate from the resolution of conflicting interaction records during data cleaning?

-- Analytical Rationale
-- During data cleaning, conflicting attribute values associated with the same interaction key were replaced with NULL to avoid arbitary selection of inconsistent information.
-- Tracing the affected interaction back to the original dataset will help establish the origin of the missing recommendation surface identifier.

SELECT 
	e.user_id,
	e.video_id,
	e.time_ms,
	e.tab AS 
		cleaned_tab,
	COUNT(i.time_ms) AS
		original_records,
	COUNT(DISTINCT i.tab) AS 
		distinct_original_tabs,
	ARRAY_AGG(DISTINCT i.tab ORDER BY i.tab) AS
		original_tab_values
FROM
	interactions_with_engagement_features AS e
LEFT JOIN
	interactions AS i
ON
	e.user_id= i.user_id
AND
	e.video_id= i.video_id
AND
	e.time_ms = i.time_ms
WHERE
	e.tab IS NULL
GROUP BY 
	e.user_id,
	e.video_id,
	e.time_ms,
	e.tab;

-- Findings

-- The interaction with a missing recommendation surface identifier was tracked back to two records in the original interaction dataset.
-- Both records shared the same user_id, video_id and time_ms but contained conflicting tab identifiers of 0 and 1. 
-- The Null value originated from the conflict resolution process implemented during data cleaning.
-- This confirms that the previously established conflict resolution logic functioned as intended for this interaction.

-- Analytical Decision

-- The affected interaction will be retained in the analytical dataset to preserve interaction and creator exposure history.
-- It will be excluded from recommendation surface-specific comparisons because its original surface cannot be reliably determined.
-- No imputation will be performed to avoid introducing unsupported assumptions.

-- 4.7.2 Comparing Baseline Engagement Rates Across Recommendation Surfaces

-- How do baseline engagement rates differ across recommendation surfaces?

-- Analytical Rationale
-- Differences in engagement behaviour across recommendation surfaces may influence the observed relationship between repeated creator exposure and user engagement.
-- Assessing surface-specific engagement rates will help determine whether recommendation surfaces should be accounted for in subsequent analyses.

SELECT
	tab, 
	COUNT(*) AS
		total_interactions,
	COUNT(DISTINCT user_id) AS
		distinct_users,
	SUM(watch_time_eligible) AS
		eligible_interactions,
	ROUND(
	AVG(is_click) * 100.0, 4
	)AS click_rate_pct,
	ROUND(
	AVG (long_view) * 100.0, 4
	)AS long_view_rate_pct,
	ROUND(
	AVG(watch_time_ratio_capped) * 100.0, 4
	)AS avg_capped_watch_time_pct,
	ROUND(
		(PERCENTILE_CONT(0.50)
			WITHIN GROUP (
				ORDER BY watch_time_ratio_capped
			)):: NUMERIC * 100.0 , 4
	) AS median_capped_watch_time_pct,

	ROUND(
	AVG(is_like) * 100.0, 4
	)AS like_rate_pct,
	ROUND(
	AVG(is_hate) * 100.0, 4 
	)AS negative_feedback_rate_pct,
	ROUND(
	AVG(is_profile_enter)* 100.0, 4
	)AS profile_entry_rate_pct,
	ROUND(
	AVG(is_follow) * 100.0, 4
	)AS follow_rate_pct,
	ROUND(
	AVG(is_comment) * 100.0, 4
	)AS comment_rate_pct,
	ROUND(
	AVG(is_forward) * 100.0, 4
	)AS forward_rate_pct,
	ROUND(
	AVG(is_excess_playback) * 100.0, 4
	)AS excess_playback_rate_pct

FROM 
	interactions_with_engagement_features
WHERE
	tab IS NOT NULL
GROUP BY 
	tab
ORDER BY 
	total_interactions DESC;

-- Findings

-- Substantial differences in baseline engagement rates were observed across recommendation surfaces. 
-- Among the three dominant recommendation surfaces, tab 4 exhibited the highest click rate (56.1253%), long-view rate (42.8423%) and average capped watch-time ratio (45.8795%).
-- Tab 0 exhibited considerly low engagement, with a click rate of 12.0151%, a long-view rate of 3.9650% and a median capped watch-time ratio of 0%.
-- Negative feedback rates also varied considerably across recommendation surfaces. 
-- Tab 0 exhibited a negative feedback rate of 0.3377%, approximately 10.4 times the rate observed on Tab 1 (0.0324%).
-- Tab 9 and 10 exhibited click rates of 99.5276% and 99.8947%, respectively.
-- Conversely, Tab 14 recorded a click rate of 0% despite exhibiting a long-view rate of 47.4157%.
-- These extreme differences raise concerns regarding the comparability of click behaviour across recommendation surfaces. 
-- However, Tabs 9, 10 and 14 represented only 78, 47 and 4 distinct users, respectively, limiting the generalizability of these findings.

-- Analytical Implications

-- Recommendation surface represents a potential confounding factor in the relationship between repeated creator exposure and user engagement.
-- Differences in recommendation surface composition across exposure frequency groups could influence aggregate engagement patterns. 
-- Further investigation is required to establish whether recommendation surface composition varies across daily creator exposure groups. 

-- 4.7.3 Distribution of Recommendation Surfaces Across Daily Creator Exposure Groups

-- Does the distribution of recommendation surfaces change as users encounter the same creator repeatedly within a calendar day?

-- Analytical Rationale

-- Previous findings identified substantial differences in baseline engagement rates across recommendation surfaces. 
-- Changes in recommendation surface composition across exposure frequency groups could influence aggregate engagement patterns.
-- Examining these distributions will help identify potential confounding effects when evaluating the recommendation fatigue.

SELECT
	daily_creator_exposure_group,
	tab,
	COUNT(*) AS
		total_interactions,
	COUNT(DISTINCT user_id) AS
		distinct_users,
	COUNT(DISTINCT author_id) AS
		distinct_creators,
	SUM(COUNT(*)) OVER(
		PARTITION BY daily_creator_exposure_group
	)AS total_exposure_group_interactions,
	ROUND(
		COUNT(*) * 100.0/
		SUM (COUNT(*)) OVER(
			PARTITION BY daily_creator_exposure_group
		), 4
	) AS surface_share_pct
FROM
	interactions_with_engagement_features
WHERE 
	tab IS NOT NULL
GROUP BY 
	daily_creator_exposure_group,
	tab
ORDER BY 
	MIN(daily_creator_exposure_number),
	total_interactions DESC;

-- Findings

-- Recommendation surface composition varied considerably aacross daily creator exposure groups.
-- The proportion of interactions associated with Tab 1 consistently decreased from 67.33% at the first exposure to 31.39% in the 11+ exposure group.
-- Conversely, the proportion associated with Tab 0 increased from 20.19% at the first exposure to 34.55% in the 11+ exposure group.
-- Tab 0 became the most represented recommendation surface within the highest exposure group.
-- The proportion associated with Tab 4 consistently increased from 7.39% at the first exposure to 24.56% in the 11+ exposure group.
-- These findings demonstrate the repeated creator exposures occur under different recommendation surface compositions. 

-- Analytical Implications

-- Previous findings established substantial differences in baseline engagement rates across recommendation surfaces.
-- The observed changes in surface composition across exposure groups indicate that aggregate engagement patterns may be influenced by recommendation surface.
-- The increasing representation of Tab 0, which exhibited relatively low viewing engagement, could contribute to declining aggregate engagement.
-- Conversely, the increasing representation of Tab 4, which exhibited relatively high viewing engagement, could partially offset such declines.
-- Recommendation surface should therefore be considered when evaluating the relationship between repeated creator exposure and engagement.

-- 4.7.4 Determining the Analytical Treatment of Recommendation Surfaces

-- How should recommendation surface differences be accounted for when investigating the relationship between repeated creator exposure and engagement?

-- Analytical Rationale

-- Previous findings established that baseline engagement rates vary considerably across recommendation surfaces.
-- Recommendation surface composition also changes across daily creator exposure groups.
-- Consequently, aggregate engagement patterns may be influenced by changes in recommendation surface composition, potentially complicating the interpretation of recommendation fatigue.

-- Analytical Decision

-- Three complementary analytical approaches will be adopted during subsequent analysis

-- 1.  Aggregate Analysis
--	All interaction records will be retained to establish overall engagement patterns across creator exposure frequencies and intervals.
--	Metric-specific eligibility criteria will continue to be applied.

-- 2. Stratified Analysis
--	Engagement patterns will be examined separately within Tabs 1, 0 and 4.
--	These surfaces collectively account for approximately 94.88% of interaction records and provide substantial user coverage.
--	Surface-specific comparisons will help assess whether observed engagement patterns persist within individual recommendation surfaces.

-- 3. Sensitivity Analysis
--	Additional analysis will assess the extent to which changes in recommendation surface composition influence aggregate engagement patterns.
-- Standardized engagement rates will be compared with unadjusted rates using the same analytical population across the three dominant surfaces.

-- Preservation of Exposure Features
-- Daily creator exposure numbers and exposure interv
als will remain defined across all recommendation surfaces.
-- Exposure sequences will be preserved during surface-specific analysis to maintain the cumulative daily exposure history of each user-creator combination.

-- Analytical Limitation

-- Accoutning for recommendation surface differences may reduce potential confounding associated with surface composition. 
-- Observed associations between repeated creator exposure and engagement cannot independently establish a casual relationship.

-- ========================================================================================================================================================================================
-- 5. Final Analytical Dataset Validation
-- =========================================================================================================================================================================================

-- Objective

-- Validate the integrity, completeness and consistency of the final feature-engineered analytical dataset before proceeding to exploratory analysis.
-- Confirm that the feature engineering process has preserved the original analytical population, maintained the intended interaction grain and correctly integrated creator exposure and 
--	engagement features.

-- 5.1 Dataset Integrity and Interaction Grain

-- Has the feature engineering process preserved interaction records, unique interaction keys, exposure occasions, entity coverage and the intended analytical observation period?

SELECT 
	COUNT(*) AS
		total_interaction_records,
	COUNT (DISTINCT(user_id,video_id, time_ms)) AS
		distinct_interaction_records,
	COUNT(DISTINCT (user_id, author_id, interaction_date, time_ms)) AS
		distinct_exposure_occasions,
	COUNT(DISTINCT user_id) AS
		distinct_users,
	COUNT(DISTINCT video_id) AS
		distinct_videos,
	COUNT(DISTINCT author_id) AS
		distinct_creators,
	COUNT(DISTINCT interaction_date) AS
		distinct_interaction_dates,
	MIN(interaction_date) AS
		earliest_interaction_date,
	MAX(interaction_date) AS
		latest_interaction_date,
	COUNT(*) FILTER(
		WHERE user_id IS NULL
		OR 	video_id IS NULL
		OR	author_id IS NULL
		OR time_ms IS NULL
		OR interactions_timestamp IS NULL
		OR interaction_date IS NULL
	)AS missing_identifiers_or_timestamps,
	COUNT(*) FILTER(
		WHERE tab IS NULL
	)AS missing_recommendation_surfaces
FROM
	interactions_with_engagement_features;

-- Validating Findings

-- The final analytical dataset contained 11,202,839 interaction records, consistent with the original analytical population established during data cleaning.
-- All user-video-timestamp combinations remained unique, preserving the intended interaction grain.
-- A total of 11,201,922 distinct creator exposure occasions were retained. 
-- Entity coverage remained consistent, comprising 1,000 users, 4,237,572 videos and 1,373,536 creators. 
-- The intended 30-day analytical observation period was preserved, spanning 8 April to 7 May 2022.
-- No missing identifiers or timestamps were identified.
-- One missing recommendation surface identifier was retained in accordance with the previously documented conflict resolution decision.
-- All dataset integrity checks returned the expected results.

-- 5.2 Validating Creator Exposure Frequency Features

-- Have daily creator exposure numbers and exposure groups remained complete, valid and consistently assigned following the integration of all engineered features?

SELECT
	COUNT(*) AS
		total_interaction_records,
	COUNT(*) FILTER(
	WHERE daily_creator_exposure_number IS NULL
	)AS missing_exposure_numbers,
	COUNT(*) FILTER(
	WHERE daily_creator_exposure_group IS NULL
	)AS missing_exposure_groups,
	MIN(daily_creator_exposure_number) AS
		minimum_exposure_number,
	MAX(daily_creator_exposure_number) AS
		maximum_exposure_number,
	COUNT(DISTINCT daily_creator_exposure_group) AS
		distinct_exposure_groups,
	COUNT(*) FILTER(
	WHERE daily_creator_exposure_number <= 0
	)AS zero_or_negative_exposure_numbers,
	COUNT(*) FILTER(
		WHERE daily_creator_exposure_group
			IS DISTINCT FROM
			CASE
				WHEN daily_creator_exposure_number
					BETWEEN 1 AND 5
					THEN daily_creator_exposure_number :: TEXT

				WHEN daily_creator_exposure_number
					BETWEEN 6 and 10
					THEN '6-10'

				WHEN daily_creator_exposure_number >= 11
					THEN '11+'
		END
	)AS incorrect_exposure_group_assignments
 FROM
	interactions_with_engagement_features;

-- Validating Findings

-- All 11,202,839 interaction records contained non-NULL daily creator exposure numbers and corresponding exposure groups.
-- Daily creator exposure numbers ranged from 1 to 92, consistent with earlier findings.
-- All seven predefined exposure frequency groups were represented in the final analytical dataset.
-- No zero or negative exposure numbers were identified.
-- No inconsistencies were identified  between daily creaotr exposure numbers and their corresponding exposure group assignments. 
-- All exposure frequency validation checks returned the expected results.

-- 5.3 Validating Exposure Interval Features

-- Have exposure intervals and their corresponding classifications remained complete, valid and consistent following the integration of all engineered feauters.

SELECT
	COUNT(*) AS
		total_interaction_records,
	COUNT (DISTINCT exposure_interval_group) AS
		distinct_exposure_interval_group,
	COUNT(*) FILTER(
		WHERE exposure_interval_group IS NULL
	)AS missing_exposure_interval_groups,
	COUNT(*) FILTER(
		WHERE daily_creator_exposure_number = 1
	)AS first_exposure_number,
	COUNT(*) FILTER(
		WHERE daily_creator_exposure_number > 1
	)AS repeated_exposure_number,
	COUNT(*) FILTER(
		WHERE daily_creator_exposure_number = 1
		AND previous_exposure_time_ms IS NOT NULL
	)AS first_exposure_with_previous_timetamp,
	COUNT(*) FILTER(
		WHERE daily_creator_exposure_number > 1
		AND previous_exposure_time_ms IS NULL
	) AS repeated_exposures_without_previous_timestamp,
	COUNT(*) FILTER(
		WHERE daily_creator_exposure_number = 1
		AND exposure_gap_ms IS NOT NULL
	)AS first_exposures_with_populated_gaps,
	COUNT(*) FILTER(
		WHERE daily_creator_exposure_number > 1
		AND exposure_gap_ms IS NULL
	)AS repeated_exposures_with_missing_gaps,
	COUNT(*) FILTER(
		WHERE exposure_gap_ms <=0 
	)AS zero_or_negative_exposure_gaps,
	COUNT(*) FILTER(
		WHERE exposure_interval_group IS DISTINCT FROM
			CASE
				WHEN daily_creator_exposure_number = 1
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

				WHEN exposure_gap_minutes >=720
					THEN '12+ hours'
			END
	)AS incorrect_interval_group_assignments

FROM 
	interactions_with_engagement_features;


-- Validation Findings

-- All 11,202,839 interaction records contained valid exposure interval classifications.
-- All seven predefined exposure interval groups were represented in the final analytical dataset.
-- Of the total interaction records, 10,212,196 corresponded to first exposure occasions and 990,643 corresponded to repeated exposure occasions. 
-- All first exposure recorded contained NULL previous exposure timestamps and exposure gaps.
-- All repeated exposure records contained non-NULL previous exposure timestamps and positive exposure gaps.
-- No inconsistencies were identified between calculated exposure intervals and their corresponding interval group assignments.
-- All exposure interval validation checks returned the expected results.

-- 5.4 Validating Engagement Indicators

-- Have engagement indicators retained ther expected binary values and previously documented value patterns following feature engineering?

SELECT
COUNT(*) AS
	total_interaction_records,
COUNT(*) - COUNT (is_click) AS
	missing_click_indicators,
COUNT(*) - COUNT(is_like) AS
	missing_like_indicators,
COUNT(*)- COUNT(is_follow) AS
	missing_follow_indicators,
COUNT(*) - COUNT(is_comment) AS
	missing_comment_indicators,
COUNT(*) - COUNT(is_forward) AS
	missing_forward_indicators,
COUNT(*) - COUNT(is_hate) AS
	missing_hate_indicators,
COUNT(*) - COUNT(long_view) AS
	missing_long_view_indicators,
COUNT(*) - COUNT(is_profile_enter) AS
	missing_profile_entry_indicators,
COUNT(*) FILTER(
	WHERE is_click NOT IN (0,1)
	OR  is_like NOT IN (0,1)
	OR is_follow NOT IN (0,1)
	OR is_comment NOT IN (0,1)
	OR is_forward NOT IN (0,1)
	OR is_hate NOT IN (0,1)
	OR long_view NOT IN (0,1)
	OR is_profile_enter NOT IN (0,1)
)AS records_with_invalid_engagement_indicators

FROM
	interactions_with_engagement_features;

-- Validating Findings

-- All eight engagement indicators retained their expected binary values of 0 and 1 wherever populated.
-- A total of 66 missing engagement indicator values were identified across the eight engagement features.
-- Missing-value counts remained consistent with the findings established in section 4.1.
-- No interaction records contained invalid engagement indicator values.
-- The previously documented missing-value patterns were preserved throughout feature engineering.
-- All engagement indicator validation checks returned the expected results. 


-- 5.5 Validating Watch-Time features

-- Have the engineered watch-time features retained their expected eligibility classifications, numerical boundaries and missing-value patterns within the final analytical dataset?

SELECT 
	COUNT(*) AS
		total_interaction_records,
	COUNT(*) FILTER(
		WHERE watch_time_eligible= 1
	)AS eligible_interactions,
	COUNT(*) FILTER(
		WHERE watch_time_eligible=0
	)AS ineligible_interactions,
	COUNT(*) FILTER(
		WHERE is_excess_playback = 1
	)AS excess_playback_interactions,
	COUNT(*) FILTER(
		WHERE is_excess_playback=0
	)AS non_excess_playback_interactions,
	COUNT(*) FILTER(
		WHERE is_excess_playback IS NULL
	)AS missing_excess_playback_indicators,
	COUNT(*) FILTER(
		WHERE watch_time_ratio < 0
	)AS negative_watch_time_ratios,
	COUNT(*) FILTER(
		WHERE watch_time_ratio_capped NOT BETWEEN 0 and 1
	)AS capped_ratios_outside_valid_range,
	COUNT(*) FILTER(
		WHERE watch_time_ratio_capped > watch_time_ratio
	)AS capped_ratios_exceeding_original,
	COUNT(*) FILTER(
		WHERE watch_time_eligible = 1 
		AND (
			watch_time_ratio IS NULL
			OR watch_time_ratio_capped IS NULL
			)
	)AS eligible_records_with_missing_ratios,
	COUNT(*) FILTER(
		WHERE watch_time_eligible= 0
		AND ( 
			watch_time_ratio IS NOT NULL
			OR watch_time_ratio_capped IS NOT NULL
			)
	)AS ineligible_records_with_populated_ratios

FROM
	interactions_with_engagement_features;

-- Validation Findings

-- Of the 11,202,839 interaction records, 10,301,847 were eligible for watch-time calculations and 900,992 were ineligible.
-- A total of 1,705,120 interactions exhibited playback exceeding the recorded video duration.
-- No negative watch-time ratios were identified.
-- All populated capped watch-time ratios remained within the predefined range of 0 to 1.
-- No capped watch-time ratios exceeded their corresponding original watch-time ratios.
-- All eligible interactions contained populated original and capped watch-time ratios.
-- All ineligible interactions retained NULL values for both watch-time ratios.
-- All watch-time feature validation checks returned the expected results.


-- 5.6 Cross-Feature Consistency Validation

-- Are the engineered features mathematically and logically consistent with their underlying source attributes and related derived features?

-- Analytical Rationale

-- Individual feature validation establishes completeness and numerical validity.
-- Cross-feature validation independently verifies whether the relationships between source attributes and engineered features have been preserved.

-- 5.6.1 Exposure Feature Consistency Validation

-- Are exposure classifications, chronological relationships and calculated exposure intervals consistent with underlying timestamps?

-- Analytical Rationale
-- Cross-feature validation ensures that exposure intervals have been caculated accurately and that their representations across different time units remain mathematically consistent.

SELECT 
	COUNT(*) AS
		total_interaction_records,
	COUNT(*) FILTER(
		WHERE (daily_creator_exposure_number= 1)
		IS DISTINCT FROM
			(exposure_interval_group='first_exposure')
	)AS incorrect_first_exposure_classifications,
	COUNT(*) FILTER(
		WHERE previous_exposure_time_ms >= time_ms
	)AS chronological_inconsistency,
	COUNT(*) FILTER(
		WHERE exposure_gap_ms IS DISTINCT FROM
		(time_ms - previous_exposure_time_ms)
	) AS incorrect_exposure_gap_ms,
	COUNT(*) FILTER(
		WHERE exposure_gap_seconds IS DISTINCT FROM
		(exposure_gap_ms/1000.0)
	)AS incorrect_exposure_gap_seconds,
	COUNT(*) FILTER(
		WHERE exposure_gap_minutes IS DISTINCT FROM
			(exposure_gap_ms/ 60000.0)
	)AS incorrect_exposure_gap_minutes
FROM
	interactions_with_engagement_features;

-- Validation Findings

-- First exposure classifications were consistent with their corresponding daily creator exposure numbers.
-- No chronological inconsistencies were identified between previous and current exposure timestamps.
-- All calculated exposure faps in milliseconds were consistent with the difference between their corresponding exposure timestamps.
-- All converstions from milliseconds to seconds and minutes were mathematically consistent.
-- All exposure feature consistency checks returned the expected results. 

-- 5.6.2 Watch-Time Feature Consistency Validation

-- Are watch-time eligibility classifications, original watch-time rations, capped watch-time ratios and excess playback indicators consistent with their underlying playback attributes?

SELECT
	COUNT(*) AS
		total_interaction_records,
	COUNT(*) FILTER(
		WHERE watch_time_eligible IS DISTINCT FROM
			CASE
				WHEN play_time_ms >=0
					AND duration_ms > 0
					THEN 1
				ELSE 0
			END
	)AS incorrect_eligibility_assignments,
	COUNT(*) FILTER(
		WHERE watch_time_ratio IS DISTINCT FROM
			CASE
				WHEN play_time_ms >=0 
				AND duration_ms > 0
				THEN(play_time_ms * 1.0 / duration_ms)
			END
	) AS incorrect_watch_time_ratios,
	COUNT(*) FILTER(
		WHERE watch_time_ratio_capped IS DISTINCT FROM
			CASE
				WHEN play_time_ms >= 0
				AND duration_ms > 0
				THEN LEAST(play_time_ms,duration_ms)* 1.0/duration_ms
			END
	)AS incorrect_capped_watch_time_ratios,
	COUNT(*) FILTER (
		WHERE is_excess_playback IS DISTINCT FROM
			CASE 
				WHEN play_time_ms IS NULL
					OR duration_ms IS NULL
					OR play_time_ms < 0
					OR duration_ms <= 0
					THEN NULL
				WHEN play_time_ms > duration_ms
					THEN 1
				ELSE 0
			END
	)AS incorrect_excess_playback_indicators
FROM
	interactions_with_engagement_features;

-- Validation Findings

-- Watch-time eligibility classification were consistent with the underlying playback times and recorded video durations.
-- All original watch-time ratios were mathematically consistent with their corresponding source attributes.
-- All capped what-time ratios were correctly calculated and restricted to the intended range.
-- Excess playback indicators accurately reflected whether recorded playback exceeded video duration for eligible interactions.
-- No inconsistencies were identified across the four engineered watch-time features.
-- All watch-time feature consistency checks returned the expected results.

-- ========================================================================================================================================================================
-- 5.7 Final Analytical Dataset Summary
-- ========================================================================================================================================================================

-- 5.7.1 Final Analytical Dataset Overview

-- Final analytical view
-- interactions with engagement features

-- The final analytical data set integrates cleaned interaction records, creator and video metadata, daily creator exposure frequencies, 
--	exposure intervals, and engineered engagement features.

-- Dataset Coverage

-- Observation period       8 April to 7 May 2022
-- Observation days         30
-- Total interactions       11,202,839
-- Distinct users           1,000
-- Distinct videos          4,237,572
-- Distinct creators        1,373,536
-- Distinct exposures       11,201,922
-- Recommendation surfaces 15
-- Exposure groups          7
-- Exposure interval groups 7

-- Watch-Time Coverage

-- Eligible interactions    10,301,847 (91.96%)
-- Ineligible interactions     900,992 (8.04%)


-- 5.7.2 Unit of Analysis

-- The final analytical dataset maintains one record per unique user-video-timestamp combination.
-- Interaction-level grain (user_id,video_id,time_ms)
-- Creator exposure occasions are defined using distinct combinations of user, creator, calendar date, and interaction timestamp.
-- Exposure-level grain (user_id,author_id, interaction_date, time_ms)
-- Multiple videos from the same creator sharing an identical user and timestamp are treated as a single creator exposure occasion.
-- Individual video interaction records are retained to preserve the respective engagement attributes.
-- Daily creator exposer sequences reset at the beginning of each calendar day.



--5.7.3 Engineering Feature Definition

-- The following features were constructed to facilitate the analysis of repeated creator exposure and associated engagement behavior.

-- A. Creator Exposure Frequency Features

-- daily_creator_exposure_number
-- Sequential position of each distinct creator exposure occasion within a user-creator-day combination, ordered chronologically.
-- Identical timestamps share the same exposure number.

-- daily_creator_exposure_group
-- Categorical representation of daily creator exposure numbers to facilitate comparisons across exposure frequencies.
-- Categories include 1,2,3,4,5,6-10 and 11+

-- B. Creator Exposure Interval Feautres

-- previous_exposure_time_ms
-- Timestamp of the immediately preceding distinct exposure to the same creator by the same user within the same calendar day.
-- NULL for first daily exposure occasions.

-- exposure_gap_ms
-- Elapsed time between consecutive distinct creator exposure occasions, expressed in milliseconds.

-- exposure_gap_seconds
-- Exposure gap converted from milliseconds to seconds by dividing exposure_gap_ms by 1,000.

-- exposure_gap_minutes
-- Exposure gap converted from milliseconds to minutes by dividing exposure_gap_ms by 60,000.

-- exposure_interval_group
-- Categorical representation of the elapsed time between consecutive creator exposure occasions.

-- Interval classifications
-- first_exposure    No preceding daily exposure
-- Under_5_minutes   Below 5 minutes
-- 5-30_minutes      5 to below 30 minutes
-- 30mins_2_hours    30 minutes to below 2 hours
-- 2-6hours          2 to below 6 hours
-- 6-12hours         6 to below 12 hours
-- 12+ hours         12 hours or more


-- C. Watch-Time Engagement Features

-- watch_time_eligible
-- Binary indicator identifying interactions eligible for duration-normalized watch-time calculations.
-- 1= Non-negative playback time and positive duration
-- 0= Missing or invalid playback attributes

-- watch_time_ratio
-- Ratio of recorded playback time to video duration.
-- Calulated as play_time_ms / duration_ms.
-- Values exceeding 1 are retained.
-- NULL for ineligible interactions. 

-- watch_time-ratio_capped
-- watch-time ratio restricted to maximum of 1 to limit the influence of excess playback.
-- Calculated as LEAST (watch_time_ratio, 1.0) for eligible interactions.
-- NULL for ineligible interactions.

-- is_excess_playback
-- Binary indicator identifying interactions were recorded playback exceeds the video duration.
-- 1= Playback exceeds video duration
-- 0= Playback is equal to or below video duration
-- NULL= Ineligible interaction



-- 5.7.4 Missing-Value Treatment

-- Missing values were handled according to their origin, analytical relevance and the requirements of individual engagement metrics.
-- Interaction records were preserved wherever possible to maintain the integrity of creator exposure histories.

-- A. Missing Video Metadata

-- Missing video metadata was retained within the analytical dataset.
-- A total of 900,566 interaction records contained missing video_duration metadata data, while 277,938 contained missing tag information.
-- Interaction-level duration_ms was used for watch-time calculations.
-- Records with missing metadata remained available for analyses that did not require those attributes.

-- B. Missing Engagement Attributes

-- Conflicting attribute values identified during data cleaning were retained as NULL to avoid arbitrary selection of inconsistent information.
-- A total of 66 missing values were identified across the eight binary engagement indicators.
-- Missing engagement indicators where excluded from their respective metric denominators through POSTgreSQL equal aggregate functions.
-- Missing engagement indicators were not replaced with zero, as doing so would incorrectly interpret unknown engagement outcomes as non-engagement.

-- C. Structurally Undefined Exposure Intervals 

-- First daily creator exposure occasions have no preceding exposure within the same calendar day.
-- Previous exposure timestamps and exposure gaps were therefore retained as NULL for these records.
-- Such records were explicitly classified under the first_exposure interval group.
-- Undefined exposure intervals were excluded from numerical exposure interval calculations while remaining available for engagement comparisons.

-- D. Watch-Time Ineligibility

-- Watch-time ratio calculation required non-negative playback time and a positive video duration.
-- A total of 900,992 interactions were classified as ineligible for watch-time ratio calculations.
-- Original watch-time ratios, capped watch0time ratios and excess playback indicators were retained as NULL for ineligible interactions.
-- Zero playback time was retained as a valid observation whenever video duration was positive.
-- Ineligible interactions remained available for exposure analysis and other engagement metrics.

-- E. Missing Recommendation Surface

-- One interaction contained a NULL recommendation surface identifier following conflict resolution.
-- The affected interaction was retained in the analytical dataset to preserve exposure history.
-- It was excluded from surface-specific comparisons because its original recommendation surface could not be reliably determined.

-- Overall Missing-Value Policy

-- No blanket imputation or complete case deletion was applied during feature engineering.
-- Metric-specific eligibility criteria and non-null observations were used to maximize available analytical information while preserving the original interaction and exposure histories.
-- Differences in metric-specific denominators will be considered while interpreting subsequent analytical findings.



-- 5.7.5 Analytical Decisions and Limitations

-- A. Analytical Decisions

-- 1. Definition of Creator Exposure

-- Creator exposure occasions were defined using distinct user-creator-date-timestamp combinations.
-- Multiple videos from the same creator sharing an identical user and timestamp were assigned the same exposure number to avoid artificially inflating creator exposure frequency.

-- 2. Daily Exposure Boundaries

-- Creator exposure sequences were constructed independently within each calendar day using standardized Asia/Shanghai timestamps.
-- Exposure numbers reset at the beginning of each calendar day to align with the research objective of investigating within-day repeated creator exposure.

-- 3. Exposure Frequency Grouping

-- Individual exposure numbers were retained for the first five creator exposure occasions.
-- Higher exposure frequencies were consolidated into 6-10 and 11+ groups to mitigate declining observation volumes and improve interpretability.

-- 4. Exposure Interval Classification

-- Exposure intervals were categorized into predefined time ranges to facilitate comparisons between closely spaced and widely separated exposures.
-- Short exposure intervals were retained because insufficient evidence existed to classify them as erroneous observations.

-- 5. Watch-Time Normalization

-- Playback time was normalized by video duration to facilitate comparisons across videos of different lengths.
-- The capped watch-time ratio was selected as the primary duration-normalized engagement metric to limit the influence of excess playback.
-- Original watch-time ratios were retained for sensitivity analysis.

-- 6. Measures of Central Tendency

-- Both mean and median capped watch-time ratios will be reported due to the observed right-skewed distribution of watch-time ratios.
-- The median provides a measure of typical viewing behaviour that is less sensitive to extreme values.

-- 7. Engagement Metric Selection

-- Engagement metrics were classified according to their analytical relevance, availability and observed event frequencies.
-- Metrics with limited event counts will be interpreted cautiously, particularly within higher exposure frequency groups.

-- 8. Recommendation Surface Treatment

-- Recommendation surface was identified as a potential confounding variable.
-- Aggregate, surface-specific and sensitivity analyses will be conducted to assess the robustness of observed engagement patterns.
-- Existing creator exposure sequences will be  preserved during surface-specific comparisons.



-- B. Analytical Limitations


-- 1. Observational Nature of the Dataset

-- The dataset contains observational interaction records generated within an existing recommendation environment.
-- Associations between repeated creator exposure and engagement cannot independently establish a causal relationship.

-- 2. Exposure Measurement

-- Recorded interactions are used as a proxy for creator exposure.
-- The available records cannot establish whether users consciously noticed or recognized every creator presented to them.

-- 3. Daily Observation Boundaries

-- Daily exposure sequences do not account for creator exposures occurring on previous days.
-- Potential cumulative or cross-day recommendation fatigue is outside the scope of this analysis.

-- 4. Interpretation of Playback Behaviour

-- Playback exceeding video duration may reflect repeated viewing, automatic looping or other unobserved playback mechanisms.
-- Excess playback cannot independently establish intentional rewatching.
-- Similarly, zero playback cannot independently establish intentional content avoidance.

-- 5. Unequal Observation Coverage

-- Higher exposure frequency groups contain substantially fewer interaction records, distinct users and distinct creators.
-- Comparisons across exposure groups may therefore reflect differences in population composition alongside changes in engagement behaviour.

-- 6. Recommendation Surface Differences

-- Engagement behaviour and recommendation surface composition vary across exposure frequency groups.
-- Surface-specific analyses may reduce the influence of these differences, although other unobserved confounding factors may remain.

-- 7. Interaction-Level Weighting

-- A single creator exposure occasion may correspond to multiple video interaction records.
-- Interaction-level engagement calculations may therefore assign greater weight to exposure occasions containing multiple videos.

-- 8. Recommendation Fatigue Measurement

-- Recommendation fatigue is not directly observed within the dataset.
-- Changes in engagement indicators will be examined as potential behavioural signals of fatigue.
-- Alternative explanations may include changes in content relevance, user preferences, creator familiarity and recommendation mechanisms.

-- 9. Generalizability

-- The analytical dataset represents 1,000 users observed over a 30-day period.
-- Findings may not generalize to the entire platform population, other observation periods or different recommendation environments.



-- 5.7.6 Final Validation Conclusion

-- The feature engineering process was completed successfully, integrating creator metadata,  exposure frequency, exposure intervals and
-- 		engagement features into a unified analytical view.
-- All 11,202,839 interaction records were preserved throughout feature engineering, maintaining the intended interaction-level grain and analytical
-- 	observation period.
-- A total of 11,201,922 distinct creator exposure occasions were identified across 1,000 users and 1,373,536 creators.

-- Validation Summary

-- Dataset integrity and interaction uniqueness were successfully validated.
-- Creator exposure numbers and frequency group assignments were complete and consistent.
-- Exposure interval calculations, chronological relationships and interval classifications returned no inconsistencies.
-- Engagement indicators retained their expected binary values and previously documented  missing-value patterns.
-- Watch-time eligibility classifications, original watch-time ratios, capped watch-time ratios and excess playback indicators were consistent with
-- 		their underlying source attributes.
-- All cross-feature consistency checks returned zero discrepancies.

-- Analytical Readiness

-- The final analytical view,	interactions_with_engagement_features, is considered ready for exploratory data analysis
-- 		and subsequent recommendation fatigue analysis, subject to the documented analytical limitations.
-- Subsequent analysis will investigate how user engagement varies across repeated creator exposure frequencies and exposure intervals,
-- 		while accounting for recommendation surface differences and potential confounding factors.

-- =========================================================================================================================================================
-- END OF FEATURE ENGINEERING AND VALIDATION
-- =========================================================================================================================================================


