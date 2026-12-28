-- ========================================================================================================================================
-- 05. EXPLORATORY DATA ANALYSIS
-- ========================================================================================================================================

-- Objective

-- Investigate how user engagement varies across repeated creator exposures, exposure intervals, and recommendation surfaces.
-- Identify behavioral patterns that may indicate potential recommendation fatigue and establish hypothesis for subsequent statistical analysis.

-- Analytical dataset
-- interactions_with_engagement_features

-- Observation period
-- April 8 to May 7, 2022.

-- Analytical Population
-- 11,202,839 interactions
-- 1,000 distinct users
-- 1,373,536 distinct creators

-- ========================================================================================================================================
-- 1. Engagement Across Daily Creator Exposure Frequencies
-- ========================================================================================================================================

-- 1.1 Investigating primary engagement metrics

-- How does user engagement change as users encounter the same creator repeatedly within a calendar day?
CREATE OR REPLACE VIEW engagement_by_daily_creator_exposure AS
SELECT
	daily_creator_exposure_group,
	COUNT(*) AS
		total_interactions,
	COUNT(DISTINCT(user_id,author_id, interaction_date, time_ms)) AS
		distinct_exposure_occasions,
	COUNT(DISTINCT user_id) AS
		distinct_users,
	COUNT(DISTINCT author_id) AS
		distinct_creators,
	SUM (watch_time_eligible) AS
		eligible_interactions,
	AVG(watch_time_eligible) * 100.0 AS 
		watch_time_eligibility_pct, 
	AVG(is_click) * 100.0 AS 
		click_rate_pct,
	AVG(long_view) * 100.0 AS 
		long_view_rate_pct,
	AVG(watch_time_ratio_capped) * 100.0 AS 
		avg_capped_watch_time_pct,
	MIN(daily_creator_exposure_number) AS
		exposure_order,
	(PERCENTILE_CONT(0.50) WITHIN GROUP(
		ORDER BY watch_time_ratio_capped
	)):: NUMERIC * 100.0 AS
	median_capped_watch_time_pct
FROM
	interactions_with_engagement_features
GROUP BY 
	daily_creator_exposure_group;


SELECT
	daily_creator_exposure_group,
	exposure_order,
	total_interactions,
	distinct_exposure_occasions,
	distinct_users,
	distinct_creators,
	eligible_interactions,
	ROUND(watch_time_eligibility_pct, 4) AS
		watch_time_eligibility_pct,
	ROUND(click_rate_pct,4) AS
		click_rate_pct,
	ROUND(long_view_rate_pct, 4) AS
		long_view_rate_pct,
	ROUND(avg_capped_watch_time_pct, 4) AS
		avg_capped_watch_time_pct,
	ROUND(median_capped_watch_time_pct, 4) AS
		median_capped_watch_time_pct
FROM
	engagement_by_daily_creator_exposure
ORDER BY
	exposure_order;

-- Findings

-- All four primary engagement metrics declined between the first and second creator exposures.
-- Click rates decreased from 38.40% at the first exposure to 30.27% in the 6-10 exposure group before increasing to 31.97% in 11+ group.
-- Long view rate exhibited are similar pattern, declining from 26.71% to 20.09% before increasing slightly to 20.52%.
-- Both mean and median capped watch-time ratios declined consistently across successive exposure groups.
-- Mean capped watch-time ratios decreased from 32.53% at the first exposure to 20.23% in the 11+ exposure group.
-- Median capped watch–time ratios exhibited the largest relative decline, decreasing from 11.73% to 1.65%.
-- Watch-time eligibility increased from 91.65% to 99.04% across the same exposure groups.
-- Distinct user and creator coverage declined considerably at higher exposure frequencies.
-- The highest exposure group represented 250 distinct users and 761 distinct creators.


-- Analytical Implications

-- The observed decline in primary engagement metrics is consistent with potential recommendation fatigue.
-- The continued decline in watch-time ratios alongside the partial recovery of click and long-view rates at higher exposure frequencies, warrants further investigation.
-- Differences in recommendation surface composition, watch-time eligibility and user and creator coverage may contribute to the observed patterns.
-- Additional stratified and within–user–creator comparisons are required before drawing conclusions regarding recommendation fatigue.

-- 1.2 Quantifying Engagement Changes Relative to First Exposure

-- How substantially do primary engagement metrics change across successive creator exposure groups relative to the first daily exposure?

-- Analytical Rationale

-- First daily creator exposures provide a baseline against which subsequent exposures can be compared.
-- Both absolute percentage-point changes and relative percentage changes will be calculated to quantify the magnitude of observed engagement differences.

WITH engagement_baseline AS(
	SELECT
		*,
		FIRST_VALUE(click_rate_pct) OVER exposure_window
			AS baseline_click_rate_pct,
		FIRST_VALUE(long_view_rate_pct) OVER exposure_window
			AS baseline_long_view_rate_pct,
		FIRST_VALUE (avg_capped_watch_time_pct) OVER exposure_window
			AS baseline_avg_capped_watch_time_pct,
		FIRST_VALUE(median_capped_watch_time_pct) OVER exposure_window
			AS baseline_median_capped_watch_time_pct
	FROM
		engagement_by_daily_creator_exposure

	WINDOW exposure_window AS(
		ORDER BY exposure_order
	)
)

SELECT 
	daily_creator_exposure_group,
		total_interactions, 
		ROUND(
			click_rate_pct, 4
		)AS click_rate_pct,
		ROUND(
			click_rate_pct - baseline_click_rate_pct , 4
		)AS click_rate_change_pp,
		ROUND(
			(click_rate_pct - baseline_click_rate_pct) * 100.0 / 
			NULLIF(baseline_click_rate_pct,0), 4
		)AS click_rate_change_pct,
		ROUND(
			long_view_rate_pct, 4
		)AS long_view_rate_pct,
		ROUND(
			long_view_rate_pct - baseline_long_view_rate_pct , 4
		)AS long_view_rate_pp,
		ROUND(
			(long_view_rate_pct- baseline_long_view_rate_pct) * 100.0/
			NULLIF(baseline_long_view_rate_pct, 0), 4
		)AS long_view_change_pct,
		ROUND(
			avg_capped_watch_time_pct, 4
		)AS avg_capped_watch_time_pct,
		ROUND(
			(avg_capped_watch_time_pct - baseline_avg_capped_watch_time_pct) , 4
		)AS avg_watch_time_change_pp,
		ROUND(
			(avg_capped_watch_time_pct - baseline_avg_capped_watch_time_pct) * 100.0 /
			NULLIF(baseline_avg_capped_watch_time_pct, 0) , 4
		)AS avg_watch_time_change_pct,
		ROUND(
			median_capped_watch_time_pct , 4
		)AS median_capped_watch_time_pct,
		ROUND(
			(median_capped_watch_time_pct - baseline_median_capped_watch_time_pct) , 4
		)AS median_capped_watch_time_change_pp,
		ROUND(
			(median_capped_watch_time_pct - baseline_median_capped_watch_time_pct) * 100.0 / 
				NULLIF(baseline_median_capped_watch_time_pct,0), 4
		)AS median_watch_time_change_pct
		
FROM 
	engagement_baseline
ORDER BY 
	exposure_order ASC;

-- Findings

-- All four primary engagement metrics exhibited lower values across repeated exposure groups relative to the first daily creator exposure.
-- At the second exposure, click creates decline by 10.17%. and long–view reads decline by 13.01& relative to their respective baselines.
-- Mean and median capped watch-time ratios declined by 12.55 % and 34.53%, respectively, at the second exposure.
-- Click and long-view rates exhibited their largest relative declines in the 6–10 exposure group, decreasing by 21.18% and 24.78%, respectively.
-- Both metrics subsequently exhibited a partial recovery in 11+ exposure group.
-- Mean capped watch-time ratios declined consistently across successive exposure groups, reaching a relative decline of 37.80% in the 11+ group.
-- Median watch–time ratio exhibited the greatest relative decline among the four primary engagement metrics, reaching 85.92% below baseline in the 11+ exposure group.
-- In absolute terms, mean and median capped watch–time ratios declined by 12.30 and 10.08 percentage points, respectively, between the first and highest exposure groups.

-- Analytical Implications

-- Engagement differences were observable as early as the second daily creator exposure.
-- The magnitude of these differences varied across engagement dimensions, with watch-time metrics exhibiting sustained declines at higher exposure frequencies.
-- The divergence between click behavior and viewing depth warrants further investigation.
-- These findings are consistent with potential recommendation fatigue, although differences in user populations, creator composition and recommendation surfaces
-- 		may contribute to the observed patterns.
-- Further analysis is required to assess the robustness of these associations.


-- 1.3 Engagement Changes Between Consecutive Exposure Groups

-- How does engagement change between successive daily creator exposure groups?

-- Analytical Rationale

-- Measuring consecutive engagement changes helps identify where the largest incremental declines occur and whether engagement declines accelerate, 
--		stabilize or reverse at higher exposure frequencies.
-- The LAG() window function will be used to retrieve engagement metrics from the preceding exposure group.




