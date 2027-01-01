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

-- First daily creator exposures provide a previous against which subsequent exposures can be compared.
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

WITH previous_engagement AS(
	SELECT
		*,
		LAG(daily_creator_exposure_group)
			OVER exposure_window AS previous_exposure_group,
		LAG(click_rate_pct)
			OVER exposure_window AS previous_click_rate_pct,
		LAG(long_view_rate_pct)
			OVER exposure_window AS previous_long_view_rate_pct,
		LAG(avg_capped_watch_time_pct)
			OVER exposure_window AS previous_avg_capped_watch_time_pct,
		LAG(median_capped_watch_time_pct)
			OVER exposure_window AS previous_median_capped_watch_time_pct
	FROM
		engagement_by_daily_creator_exposure
	WINDOW exposure_window AS(
		ORDER BY exposure_order
	)
)

SELECT 
	daily_creator_exposure_group,
	previous_exposure_group,
	total_interactions,
	ROUND(
			click_rate_pct, 4
	)AS click_rate_pct,
	ROUND(
		click_rate_pct - previous_click_rate_pct , 4
	)AS click_rate_change_pp,
	ROUND(
		(click_rate_pct - previous_click_rate_pct) * 100.0 / 
			NULLIF(previous_click_rate_pct,0), 4
	)AS click_rate_change_pct,
	ROUND(
		long_view_rate_pct, 4
	)AS long_view_rate_pct,
	ROUND(
		long_view_rate_pct - previous_long_view_rate_pct , 4
	)AS long_view_rate_pp,
	ROUND(
		(long_view_rate_pct- previous_long_view_rate_pct) * 100.0/
		NULLIF(previous_long_view_rate_pct, 0), 4
	)AS long_view_change_pct,
	ROUND(
		avg_capped_watch_time_pct, 4
	)AS avg_capped_watch_time_pct,
	ROUND(
		(avg_capped_watch_time_pct - previous_avg_capped_watch_time_pct) , 4
	)AS avg_watch_time_change_pp,
	ROUND(
		(avg_capped_watch_time_pct - previous_avg_capped_watch_time_pct) * 100.0 /
		NULLIF(previous_avg_capped_watch_time_pct, 0) , 4
	)AS avg_watch_time_change_pct,
	ROUND(
		median_capped_watch_time_pct , 4
	)AS median_capped_watch_time_pct,
	ROUND(
		(median_capped_watch_time_pct - previous_median_capped_watch_time_pct) , 4
	)AS median_capped_watch_time_change_pp,
	ROUND(
		(median_capped_watch_time_pct - previous_median_capped_watch_time_pct) * 100.0 / 
			NULLIF(previous_median_capped_watch_time_pct,0), 4
	)AS median_watch_time_change_pct
FROM 
	previous_engagement;

-- Findings:
-- The transition from the first to the second daily creator exposure recorded the largest relative decline across all four engagement metrics.
-- Click rate declined by 10.17%, long-view rate by 13.01%, average capped watch-time percentage by 12.55% and median capped watch-time percentage by 34.53%.
-- Both average and median capped watch-time percentages declined consistently across all consecutive exposure groups.
-- The 11+ exposure group exhibited a relative increase of 5.62% in click rate and 2.14% in long-view rate compared with the 6-10 exposure group.
-- However, average and median capped watch-time percentages continued to decline by 11.52% and 33.84%, respectively. 

-- Interpretation: 
-- These patterns are consistent with potential creator exposure fatigue. However, differences in recommendation surface composition, user populations and interaction
--		volumes may contribute to the observed relationships.
-- Comparisons involving grouped exposures (6-10 and 11+) represent changes between exposure categories rather than individual consecutive exposure occasions.


-- 1.4 Secondary Engagement Metrics Across Daily Creator Exposure Groups

-- How do positive engagement behaviours, negative feedback and excess playback vary across daily creator exposure groups?
-- Engagement rates are calculated using the respective non-NULL observations for each indicator.
-- Excess playback rates are calculated using eligible watch-time interactions only 

CREATE OR REPLACE VIEW secondary_engagement_by_daily_creator_exposure AS
SELECT
    daily_creator_exposure_group,
    MIN(daily_creator_exposure_number) AS exposure_order,
    COUNT(*) AS total_interactions,
    COUNT(DISTINCT user_id) AS distinct_users,
    COUNT(DISTINCT author_id) AS distinct_creators,
    SUM(watch_time_eligible) AS eligible_interactions,
    AVG(is_like) * 100.0 AS like_rate_pct,
    AVG(is_follow) * 100.0 AS follow_rate_pct,
    AVG(is_comment) * 100.0 AS comment_rate_pct,
    AVG(is_forward) * 100.0 AS forward_rate_pct,
    AVG(is_profile_enter) * 100.0 AS profile_entry_rate_pct,
    AVG(is_hate) * 100.0 AS negative_feedback_rate_pct,
    AVG(is_excess_playback) * 100.0 AS excess_playback_rate_pct
FROM
    interactions_with_engagement_features
GROUP BY
    daily_creator_exposure_group;

SELECT
    daily_creator_exposure_group,
    exposure_order,
    total_interactions,
    distinct_users,
    distinct_creators,
    eligible_interactions,
    ROUND(like_rate_pct, 4) AS like_rate_pct,
    ROUND(follow_rate_pct, 4) AS follow_rate_pct,
    ROUND(comment_rate_pct, 4) AS comment_rate_pct,
    ROUND(forward_rate_pct, 4) AS forward_rate_pct,
    ROUND(profile_entry_rate_pct, 4) AS profile_entry_rate_pct,
    ROUND(negative_feedback_rate_pct, 4) AS negative_feedback_rate_pct,
    ROUND(excess_playback_rate_pct, 4) AS excess_playback_rate_pct
FROM
    secondary_engagement_by_daily_creator_exposure
ORDER BY
    exposure_order;

-- Findings:

-- Negative feedback increased from 0.0833% at the first exposure to 0.6489% within the 6-10 exposure group, before declining slightly to 0.6155% at 11+ exposures.
-- Profile entry and excess playback rates declined consistently across successive exposure groups.
-- Comment and forward rates exhibited an overall downward trend, with some intermediate fluctuations.
-- Like rates declined through the 6-10 exposure group before increasing to 2.0004% at 11+ exposures, exceeding the first-exposure baseline.
-- Follow rates exhibited no consistent directional trend.

-- Interpretation:
-- Increasing negative feedback alongside declining profile entry, excess playback and watch-time metrics is consistent with potential creator exposure fatigue.
-- However, differences in recommendation surface composition, creator affinity, user populations and sample sizes may influence these observed patterns.
-- Further segmented analysis is required before attributing these changes to repeated creator exposure.


-- 1.5 Secondary Engagement Changes Relative to First Exposure

-- How do positive engagement, negative feedback and excess playback rates change relative to the first daily exposure to the same creator?
-- FIRST_VALUE() establishes the first_exposure baseline for each secondary engagement metric.
-- Changes are measured in both percentage points and relative percentages to account for differences in baseline engagement rates.

WITH secondary_engagement_baseline AS(
	SELECT 
		*,
		FIRST_VALUE(like_rate_pct) OVER exposure_window AS
			baseline_like_rate_pct,
		FIRST_VALUE(follow_rate_pct) OVER exposure_window AS
			baseline_follow_rate_pct,
		FIRST_VALUE(comment_rate_pct) OVER exposure_window AS
			baseline_comment_rate_pct,
		FIRST_VALUE(forward_rate_pct) OVER exposure_window
            AS baseline_forward_rate_pct,

        FIRST_VALUE(profile_entry_rate_pct) OVER exposure_window
            AS baseline_profile_entry_rate_pct,

        FIRST_VALUE(negative_feedback_rate_pct) OVER exposure_window
            AS baseline_negative_feedback_rate_pct,

        FIRST_VALUE(excess_playback_rate_pct) OVER exposure_window
            AS baseline_excess_playback_rate_pct

    FROM
        secondary_engagement_by_daily_creator_exposure

    WINDOW exposure_window AS (
        ORDER BY exposure_order
    )
)
		
SELECT
    daily_creator_exposure_group,
    exposure_order,
    total_interactions,
    distinct_users,
    eligible_interactions,

    -- Like rate
    ROUND(like_rate_pct, 4)
        AS like_rate_pct,
    ROUND(
        like_rate_pct - baseline_like_rate_pct, 4
    ) AS like_rate_change_pp,
    ROUND(
        (like_rate_pct - baseline_like_rate_pct) * 100.0 /
        NULLIF(baseline_like_rate_pct, 0), 4
    ) AS like_rate_change_pct,

    -- Follow rate
    ROUND(follow_rate_pct, 4)
        AS follow_rate_pct,
    ROUND(
        follow_rate_pct - baseline_follow_rate_pct, 4
    ) AS follow_rate_change_pp,
    ROUND(
        (follow_rate_pct - baseline_follow_rate_pct) * 100.0 /
        NULLIF(baseline_follow_rate_pct, 0), 4
    ) AS follow_rate_change_pct,

    -- Comment rate
    ROUND(comment_rate_pct, 4)
        AS comment_rate_pct,
    ROUND(
        comment_rate_pct - baseline_comment_rate_pct, 4
    ) AS comment_rate_change_pp,
    ROUND(
        (comment_rate_pct - baseline_comment_rate_pct) * 100.0 /
        NULLIF(baseline_comment_rate_pct, 0), 4
    ) AS comment_rate_change_pct,

    -- Forward rate
    ROUND(forward_rate_pct, 4)
        AS forward_rate_pct,
    ROUND(
        forward_rate_pct - baseline_forward_rate_pct, 4
    ) AS forward_rate_change_pp,
    ROUND(
        (forward_rate_pct - baseline_forward_rate_pct) * 100.0 /
        NULLIF(baseline_forward_rate_pct, 0), 4
    ) AS forward_rate_change_pct,

    -- Profile entry rate
    ROUND(profile_entry_rate_pct, 4)
        AS profile_entry_rate_pct,
    ROUND(
        profile_entry_rate_pct - baseline_profile_entry_rate_pct, 4
    ) AS profile_entry_rate_change_pp,
    ROUND(
        (profile_entry_rate_pct - baseline_profile_entry_rate_pct)
        * 100.0 /
        NULLIF(baseline_profile_entry_rate_pct, 0), 4
    ) AS profile_entry_rate_change_pct,

    -- Negative feedback rate
    ROUND(negative_feedback_rate_pct, 4)
        AS negative_feedback_rate_pct,
    ROUND(
        negative_feedback_rate_pct - baseline_negative_feedback_rate_pct, 4
    ) AS negative_feedback_rate_change_pp,
    ROUND(
        (negative_feedback_rate_pct - baseline_negative_feedback_rate_pct)
        * 100.0 /
        NULLIF(baseline_negative_feedback_rate_pct, 0), 4
    ) AS negative_feedback_rate_change_pct,

    -- Excess playback rate
    ROUND(excess_playback_rate_pct, 4)
        AS excess_playback_rate_pct,
    ROUND(
        excess_playback_rate_pct - baseline_excess_playback_rate_pct, 4
    ) AS excess_playback_rate_change_pp,
    ROUND(
        (excess_playback_rate_pct - baseline_excess_playback_rate_pct)
        * 100.0 /
        NULLIF(baseline_excess_playback_rate_pct, 0), 4
    ) AS excess_playback_rate_change_pct

FROM
    secondary_engagement_baseline
ORDER BY
    exposure_order;

-- -- Findings:
-- Negative feedback more than doubled by the second daily creator exposure, increasing by 100.55% relative to the first-exposure baseline.
-- The largest relative increase in negative feedback wasobserved within the 6-10 exposure group, reaching 679.21% above baseline, equivalent to 0.5656 percentage points.
-- Profile entry and excess playback rates declined consistently across successive exposure groups, reaching 42.63% and 40.69% below baseline, respectively,
-- 		within the 11+ exposure group.
-- Comment and forward rates declined by 49.57% and 75.82%, respectively, within the 11+ exposure group.
-- Like rates declined by 45.82% within the 6-10 exposure group before recovering to 26.63% above baseline within the 11+ exposure group.
-- Follow rates exhibited no consistent directional pattern.

-- Interpretation:
-- Increasing negative feedback alongside declining consumption and secondary engagement metrics is consistent with potential creator exposure fatigue.
-- However, differences in recommendation surface composition, creator affinity, user populations and declining sample sizes may influence these relationships.
-- Relative changes involving low-frequency engagement events should be interpreted alongside absolute rates, percentage-point changes and underlying event counts.


-- 1.6 Secondary Engagement Changes Between Consecutive Exposure Groups

-- How do secondary engagement metrics change between successive daily creator exposure groups?
-- LAG() retrieves the engagement rate associated with the immediately preceding exposure group.
-- Percentage-point and relative percetage changes are calculated to identify where engagement declines or negative feeback increases most sharply.

WITH previous_secondary_engagement AS (
	SELECT 
		*,
		LAG(daily_creator_exposure_group) OVER exposure_window AS
			previous_exposure_group,
		LAG(like_rate_pct) OVER exposure_window AS
			previous_like_rate_pct,
		LAG(follow_rate_pct) OVER exposure_window AS
			previous_follow_rate_pct,
		LAG(comment_rate_pct) OVER exposure_window AS
			previous_comment_rate_pct,
		LAG(forward_rate_pct) OVER exposure_window
            AS previous_forward_rate_pct,

        LAG(profile_entry_rate_pct) OVER exposure_window
            AS previous_profile_entry_rate_pct,

        LAG(negative_feedback_rate_pct) OVER exposure_window
            AS previous_negative_feedback_rate_pct,

        LAG(excess_playback_rate_pct) OVER exposure_window
            AS previous_excess_playback_rate_pct

    FROM
        secondary_engagement_by_daily_creator_exposure

    WINDOW exposure_window AS (
        ORDER BY exposure_order
    )
	
)
SELECT 
	daily_creator_exposure_group,
	previous_exposure_group,
	exposure_order,
	total_interactions,
	distinct_users,
	eligible_interactions,
	-- Like rate
    ROUND(
        like_rate_pct, 4
    ) AS like_rate_pct,
    ROUND(
        like_rate_pct - previous_like_rate_pct, 4
    ) AS like_rate_change_pp,
    ROUND(
        (like_rate_pct - previous_like_rate_pct) * 100.0 /
        NULLIF(previous_like_rate_pct, 0), 4
    ) AS like_rate_change_pct,

    -- Follow rate
    ROUND(
        follow_rate_pct, 4
    ) AS follow_rate_pct,
    ROUND(
        follow_rate_pct - previous_follow_rate_pct, 4
    ) AS follow_rate_change_pp,
    ROUND(
        (follow_rate_pct - previous_follow_rate_pct) * 100.0 /
        NULLIF(previous_follow_rate_pct, 0), 4
    ) AS follow_rate_change_pct,

    -- Comment rate
    ROUND(
        comment_rate_pct, 4
    ) AS comment_rate_pct,
    ROUND(
        comment_rate_pct - previous_comment_rate_pct, 4
    ) AS comment_rate_change_pp,
    ROUND(
        (comment_rate_pct - previous_comment_rate_pct) * 100.0 /
        NULLIF(previous_comment_rate_pct, 0), 4
    ) AS comment_rate_change_pct,

    -- Forward rate
    ROUND(
        forward_rate_pct, 4
    ) AS forward_rate_pct,
    ROUND(
        forward_rate_pct - previous_forward_rate_pct, 4
    ) AS forward_rate_change_pp,
    ROUND(
        (forward_rate_pct - previous_forward_rate_pct) * 100.0 /
        NULLIF(previous_forward_rate_pct, 0), 4
    ) AS forward_rate_change_pct,

    -- Profile entry rate
    ROUND(
        profile_entry_rate_pct, 4
    ) AS profile_entry_rate_pct,
    ROUND(
        profile_entry_rate_pct - previous_profile_entry_rate_pct, 4
    ) AS profile_entry_rate_change_pp,
    ROUND(
        (profile_entry_rate_pct - previous_profile_entry_rate_pct)
        * 100.0 /
        NULLIF(previous_profile_entry_rate_pct, 0), 4
    ) AS profile_entry_rate_change_pct,

    -- Negative feedback rate
    ROUND(
        negative_feedback_rate_pct, 4
    ) AS negative_feedback_rate_pct,
    ROUND(
        negative_feedback_rate_pct - previous_negative_feedback_rate_pct, 4
    ) AS negative_feedback_rate_change_pp,
    ROUND(
        (negative_feedback_rate_pct - previous_negative_feedback_rate_pct)
        * 100.0 /
        NULLIF(previous_negative_feedback_rate_pct, 0), 4
    ) AS negative_feedback_rate_change_pct,

    -- Excess playback rate
    ROUND(
        excess_playback_rate_pct, 4
    ) AS excess_playback_rate_pct,
    ROUND(
        excess_playback_rate_pct - previous_excess_playback_rate_pct, 4
    ) AS excess_playback_rate_change_pp,
    ROUND(
        (excess_playback_rate_pct - previous_excess_playback_rate_pct)
        * 100.0 /
        NULLIF(previous_excess_playback_rate_pct, 0), 4
    ) AS excess_playback_rate_change_pct

FROM
    previous_secondary_engagement
ORDER BY
    exposure_order;

-- Findings:
-- The largest relative increase in negative feedback occurred between the first and second daily creator exposures, increasing by 100.55%.
-- The largest absolute increase in negative feedback occurred between the fifth and 6-10 exposure groups, increasing by 0.2135 percentage points.
-- The transition from the fifth to the 6-10 exposure group exhibited declines across all positive engagement indicators and excess playback, accompanied by a
-- 		49.03% relative increase in negative feedback.
-- Profile entry and excess playback rates declined consistently across every consecutive exposure group.
-- The 11+ exposure group exhibited a 133.74% relative increase in like rate and a 5.14% relative decline in negative feedback compared with the 6-10 group.
-- However, comment, forward, profile entry and excess playback rates continued to decline.

-- Interpretation:
-- The observed patterns suggest that engagement responses vary across different levels of repeated creator exposure.
-- The transition into the 6-10 exposure group warrants further investigation due to simultaneous declines in positive engagement and increasing negative feedback.
-- Differences in user populations, creator affinity, recommendation surface composition and sample sizes may contribute to these patterns.
-- Grouped exposure comparisons cannot establish a precise fatigue threshold or a causal relationship between repeated exposure and engagement deterioration.

-- 1.7 Summary of Engagement Patterns Across Daily Creator Exposure Groups
--	----------------------------------------------------------------------------------------------------------------------------------------------------------

-- 1.7.1 Primary Engagement Patterns
-- ----------------------------------------------------------------------------

-- Primary engagement metrics generally declined as daily exposure to the same creator increased.
-- Compared with the first exposure, the 6-10 exposure group recorded a 21.18% decline in click rate and a 24.78% decline in long-view rate.
-- Average and median capped watch-time percentages declined consistently across all successive exposure groups.
-- By the 11+ exposure group, average capped watch-time percentage had declined by 37.80%, while median capped watch-time percentage had declined by 85.92% relative
-- 	to the first-exposure baseline.
-- The largest relative decline across all four primary engagement metrics occurred between the first and second daily creator exposures when comparing
-- 	consecutive exposure groups.

-- 1.7.2 Secondary Engagement Patterns
-- ----------------------------------------------------------------------------

-- Profile entry and excess playback rates declined consistently as daily creator exposure increased.
-- Compared with the first exposure, the 11+ exposure group recorded a 42.63% decline in profile entry rate and a 40.69% decline in excess playback rate.
-- Comment and forward rates exhibited overall downward trends, although intermediate fluctuations were observed.
-- Negative feedback increased from 0.0833% at the first exposure to 0.6489% within the 6-10 exposure group.
-- This represents an increase of 0.5656 percentage points and a relative increase of 679.21%.
-- Like and follow rates exhibited less consistent patterns, suggesting that different engagement behaviours may respond differently to repeated creator exposure.

-- 1.7.3 Potential Recommendation Fatigue Signals
-- ----------------------------------------------------------------------------

-- Several observed patterns are consistent with potential recommendation fatigue associated with repeated exposure to the same creator.
-- These include:

-- 1. Declining click and long-view rates.
-- 2. Consistent reductions in capped watch-time percentages.
-- 3. Declining profile entry and excess playback rates.
-- 4. Increasing negative feedback across most exposure groups.
-- 5. Simultaneous deterioration across multiple engagement metrics within the 6-10 exposure group relative to the fifth exposure.

-- The transition from the first to the second exposure and the transition into the 6-10 exposure group warrant further investigation.
-- The recovery in click, long-view and like rates within the 11+ exposure group suggests that the relationship between repeated exposure and engagement may be nonlinear.

-- 1.7.4 Analytical Limitations
-- ----------------------------------------------------------------------------

-- Recommendation surface composition:
-- The distribution of recommendation surfaces changes considerably across daily creator exposure groups.
-- Tab 1 accounted for 67.33% of first-exposure interactions compared with 31.39% of interactions within the 11+ group.
-- Conversely, Tab 0 increased from 20.19% to 34.55% across the same exposure groups.
-- Given the substantial differences in baseline engagement across recommendation surfaces, changes in surface composition may contribute to aggregate engagement trends.

-- Sample size and population differences:
--Interaction volumes declined from 10,212,196 records at the first exposure to 5,199 records at 11+ exposures.
-- The number of distinct users also declined from 1,000 to 250 across these exposure groups.
-- Higher exposure groups may represent users and creators with different underlying engagement characteristics.

-- Watch-time eligibility:
-- Watch-time eligibility increased from 91.65% at the first exposure to 99.04% within the 11+ exposure group.
-- Differences in eligibility may influence comparisonsof watch-time metrics across exposure groups.

-- Low-frequency engagement events:
-- Relative changes in infrequent events, particularly follows, comments and forwards, may be sensitive to small changes in underlying event counts.

-- Exposure grouping:
-- The 6-10 and 11+ exposure groups combine multiple exposure occasions, limiting the identification of precise exposure thresholds.

-- Causal interpretation:
-- These findings represent aggregate observational associations. 
-- They do not establish that repeated creator exposure causes engagement deterioration.

-- 1.7.5 Implications for Subsequent Analysis
-- ----------------------------------------------------------------------------

-- Subsequent analysis will investigate whether the observed engagement patterns persist when accounting for recommendation surface composition and the time
-- 	elapsed between consecutive creator exposures.

-- Further investigation will assess:

-- 1. Engagement patterns within individual recommendation surfaces.

-- 2. Engagement differences across creator exposure intervals.

-- 3. The combined relationship between exposure frequency, exposure intervals and user engagement.

-- 4. The consistency of observed fatigue signals across different user and creator populations.

-- These analyses will help assess whether the observed engagement deterioration persists after accounting for differences in exposure context.


-- ============================================================================
-- 2. Engagement Analysis Across Recommendation Surfaces
-- ============================================================================

-- The tab variable identifies the application contextin which a video interaction occurred and is used as
-- 	a proxy for recommendation surface.
-- Individual tab identifiers are retained because their corresponding interface names have not been established.
-- Engagement patterns are therefore interpreted at the tab level without assuming specific interface functions
-- 	or user intentions.

-- 2.1 Primary Engagement by Recommendation Surface and Exposure Group

-- Do primary engagement metrics decline with repeated daily
-- creator exposure within individual recommendation surfaces?

CREATE OR REPLACE VIEW primary_engagement_by_surface_exposure AS
SELECT
    tab,
    daily_creator_exposure_group,
    MIN(daily_creator_exposure_number) AS
        exposure_order,
    COUNT(*) AS
        total_interactions,
    COUNT(DISTINCT(
        user_id, author_id, interaction_date, time_ms
    )) AS distinct_exposure_occasions,
    COUNT(DISTINCT user_id) AS
        distinct_users,
    COUNT(DISTINCT author_id) AS
        distinct_creators,
    SUM(watch_time_eligible) AS
        eligible_interactions,
    AVG(watch_time_eligible) * 100.0 AS
        watch_time_eligibility_pct,
    AVG(is_click) * 100.0 AS
        click_rate_pct,
    AVG(long_view) * 100.0 AS
        long_view_rate_pct,
    AVG(watch_time_ratio_capped) * 100.0 AS
        avg_capped_watch_time_pct,
    (PERCENTILE_CONT(0.50) WITHIN GROUP(
        ORDER BY watch_time_ratio_capped
    ))::NUMERIC * 100.0 AS
        median_capped_watch_time_pct
FROM
    interactions_with_engagement_features
WHERE
    tab IS NOT NULL
GROUP BY
    tab,
    daily_creator_exposure_group;

SELECT	
	tab,
	daily_creator_exposure_group,
	exposure_order,
	total_interactions, 
	distinct_exposure_occasions, 
	distinct_users,
	distinct_creators, 
	eligible_interactions,
	ROUND(watch_time_eligibility_pct, 4) AS
        watch_time_eligibility_pct,
    ROUND(click_rate_pct, 4) AS
        click_rate_pct,
    ROUND(long_view_rate_pct, 4) AS
        long_view_rate_pct,
    ROUND(avg_capped_watch_time_pct, 4) AS
        avg_capped_watch_time_pct,
    ROUND(median_capped_watch_time_pct, 4) AS
        median_capped_watch_time_pct
FROM
    primary_engagement_by_surface_exposure
ORDER BY
    tab,
    exposure_order;

-- Engagement patterns varied considerably across recommendation surfaces. Tab 4 exhibited consistent declines across all four primary engagement metrics as daily creator exposure increased.
-- Tab 1 exhibited comparatively smaller declines in click and long-view rates, while Tab 0 maintained low watch-time engagement across exposure groups.
-- These findings warrant surface-specific baseline comparisons. 

-- 2.2 Primary Engagement Changes Relative to Surface-Speicific Baselines. 

-- How do primary engagement metrics change relatice to first daily creator exposure within each recommendation surface?
-- FIRST_VALUE() establishes a seperate baseline for each recommendation surface using PARTITION BY TAB

WITH surface_engagement_baseline AS(
	SELECT
		*, 
		FIRST_VALUE(click_rate_pct) OVER exposure_window AS
			baseline_click_rate_pct,
		FIRST_VALUE(long_view_rate_pct) OVER exposure_window AS
			baseline_long_view_rate_pct,
		FIRST_VALUE(avg_capped_watch_time_pct) OVER exposure_window AS
			baseline_avg_capped_watch_time_pct,
		FIRST_VALUE(median_capped_watch_time_pct) OVER exposure_window AS
			baseline_median_capped_watch_time_pct
	FROM
		primary_engagement_by_surface_exposure

	WINDOW exposure_window AS(
		PARTITION BY tab
		ORDER BY exposure_order
	)
)

SELECT 
	tab, 
	daily_creator_exposure_group,
	exposure_order,
    total_interactions,
    distinct_users,
    eligible_interactions,

    -- Click rate
    ROUND(
        click_rate_pct, 4
    ) AS click_rate_pct,
    ROUND(
        click_rate_pct - baseline_click_rate_pct, 4
    ) AS click_rate_change_pp,
    ROUND(
        (click_rate_pct - baseline_click_rate_pct) * 100.0 /
        NULLIF(baseline_click_rate_pct, 0), 4
    ) AS click_rate_change_pct,

    -- Long-view rate
    ROUND(
        long_view_rate_pct, 4
    ) AS long_view_rate_pct,
    ROUND(
        long_view_rate_pct - baseline_long_view_rate_pct, 4
    ) AS long_view_rate_change_pp,
    ROUND(
        (long_view_rate_pct - baseline_long_view_rate_pct) * 100.0 /
        NULLIF(baseline_long_view_rate_pct, 0), 4
    ) AS long_view_rate_change_pct,

    -- Average capped watch time
    ROUND(
        avg_capped_watch_time_pct, 4
    ) AS avg_capped_watch_time_pct,
    ROUND(
        avg_capped_watch_time_pct - baseline_avg_capped_watch_time_pct, 4
    ) AS avg_watch_time_change_pp,
    ROUND(
        (avg_capped_watch_time_pct - baseline_avg_capped_watch_time_pct)
        * 100.0 /
        NULLIF(baseline_avg_capped_watch_time_pct, 0), 4
    ) AS avg_watch_time_change_pct,

    -- Median capped watch time
    ROUND(
        median_capped_watch_time_pct, 4
    ) AS median_capped_watch_time_pct,
    ROUND(
        median_capped_watch_time_pct - baseline_median_capped_watch_time_pct, 4
    ) AS median_watch_time_change_pp,
    ROUND(
        (median_capped_watch_time_pct - baseline_median_capped_watch_time_pct)
        * 100.0 /
        NULLIF(baseline_median_capped_watch_time_pct, 0), 4
    ) AS median_watch_time_change_pct

FROM
    surface_engagement_baseline
ORDER BY
    tab,
    exposure_order;

-- Tab 4 exhibited consistent declines across all primary engagement metrics, with average and median capped watch-time percentages declining by 45.67% and 79.70% respectively 
--		at 11+ exposures relative to baseline. 
-- Tab 1 exhibited comparatively stable click rates despite susbtantial declines in median capped watch time. 
-- The magnitude of engagement deterioiration varied across recommendation surface. 

-- 2.3 Secondary Engagement by Recommendation Surface and Exposure Group

-- How do secondary engagement metrics and negative feedback vary across daily creator exposure groups within individual recommendation surfaces?

CREATE OR REPLACE VIEW secondary_engagement_by_surface_exposure AS
	SELECT 	
		tab, 
		daily_creator_exposure_group,
		MIN(daily_creator_exposure_number) AS
			exposure_order,
		COUNT(*) AS
			total_interactions, 
		COUNT(DISTINCT(user_id, author_id, interaction_date, time_ms)) AS
			distinct_exposure_occasions,
		COUNT(DISTINCT user_id) AS
			distinct_users, 
		COUNT(DISTINCT author_id) AS
			distinct_creators,
		SUM(watch_time_eligible) AS
			eligible_interactions, 
		AVG(is_like) * 100.0 AS
			like_rate_pct, 
		AVG(is_follow) * 100.0 AS
			follow_rate_pct, 
		AVG(is_comment) * 100.0 AS
			comment_rate_pct, 
		AVG(is_forward) * 100.0 AS
			forward_rate_pct, 
		AVG(is_profile_enter) * 100.0 AS
			profile_entry_rate_pct, 
		SUM(is_hate) AS
			total_negative_feedback,
		AVG(is_hate) * 100.0  AS
			negative_feedback_rate_pct,
		AVG(is_excess_playback)* 100.0 AS
			excess_playback_rate_pct
	FROM 
		interactions_with_engagement_features
	WHERE
		tab IS NOT NULL
	GROUP BY 
		tab, 
		daily_creator_exposure_group
	ORDER BY 
		tab,
		exposure_order;



SELECT
	tab, 
	distinct_exposure_occasions,
	daily_creator_exposure_group,
	exposure_order,
	total_interactions, 
	distinct_users, 
	distinct_creators,
	eligible_interactions, 
	ROUND(
		like_rate_pct, 4
	)AS like_rate_pct, 
	ROUND(
		follow_rate_pct, 4
	)AS follow_rate_pct, 
	ROUND(
		comment_rate_pct, 4
	)AS comment_rate_pct, 
	ROUND(
		forward_rate_pct, 4
	)AS forward_rate_pct,
	ROUND(
		profile_entry_rate_pct, 4
	) AS profile_entry_rate_pct, 
    total_negative_feedback,
	ROUND(
		negative_feedback_rate_pct, 4
	)AS negative_feedback_rate_pct,
	ROUND(
		excess_playback_rate_pct, 4
	)AS excess_playback_rate_pct
FROM
	secondary_engagement_by_surface_exposure
ORDER BY 
	tab, 
	exposure_order;

-- Negative feedback was heavily concentrated within Tab 0, accounting for 98.92% of negative feedback events within the 6-10 exposure group
--	 despite representing only 34.81% of interactions within that group.
-- Tab 1 exhibited consistently declining like rates, while Tab 4 exhibited increasing like rates at higher exposure frequencies despite declining consumption engagement.
-- Excess playback rates declined consistently across Tab 4, decreasing from 27.55% at first exposure to 10.34% within the 11+ exposure group.

-- 2.3.1 Contribution of Recommendation Surfaces to Negative Feedback 
-- Do recommendation surfaces contribute disproportionately to negative feedback relative to their interaction share within each daily creator exposure group?

WITH surface_feedback_totals AS(
	SELECT
		tab,
		daily_creator_exposure_group,
		exposure_order,
		total_interactions,
		total_negative_feedback,
		negative_feedback_rate_pct,

		SUM(total_interactions) OVER exposure_window AS
			exposure_group_interactions, 

		SUM(total_negative_feedback) OVER exposure_window AS
			exposure_group_negative_feedback
 	FROM
	 	secondary_engagement_by_surface_exposure
	WINDOW exposure_window AS(
		PARTITION BY daily_creator_exposure_group
	)		
),
surface_feedback_shares AS(
	SELECT 
		*, 
		total_interactions * 100.0 /
			NULLIF(exposure_group_interactions, 0)
				AS interaction_share_pct,

		total_negative_feedback * 100.0 /
			NULLIF(exposure_group_negative_feedback, 0)
				AS negative_feedback_share_pct
	FROM
		surface_feedback_totals
)
SELECT 
	tab, 
	daily_creator_exposure_group,
	exposure_order,
	total_interactions,
	exposure_group_interactions,
	total_negative_feedback,
	exposure_group_negative_feedback,

	ROUND(
		negative_feedback_rate_pct, 4
	)AS negative_feedback_rate_pct,

	ROUND(
		interaction_share_pct, 4
	)AS interaction_share_pct,

	ROUND(
		negative_feedback_share_pct, 4
	)AS negative_feedback_share_pct,

	ROUND(
		negative_feedback_share_pct - interaction_share_pct, 4
	)AS negative_feedback_share_gap_pp

FROM
	surface_feedback_shares
ORDER BY 
	exposure_order,
	negative_feedback_share_pct DESC,
	tab;

-- Tab 0 was consistently overrepresented in negative feedback across all daily creator exposure groups.
-- From the third exposure onward, Tab 0 accounted for more than 92% of negative feedback events, with the largest contribution 
--	gap of 65.13 percentage points occuring at the third exposure. 

-- 2.4 Secondary Engagement Changes Relative to Surface-Specific Baselines

-- How do secondary engagement metrics and negative feedback change relative to first daily creator exposure within each recommendation surface?

WITH surface_secondary_engagement_baseline AS (
    SELECT
        *,
        FIRST_VALUE(like_rate_pct) OVER exposure_window AS
            baseline_like_rate_pct,

        FIRST_VALUE(follow_rate_pct) OVER exposure_window AS
            baseline_follow_rate_pct,

        FIRST_VALUE(comment_rate_pct) OVER exposure_window AS
            baseline_comment_rate_pct,

        FIRST_VALUE(forward_rate_pct) OVER exposure_window AS
            baseline_forward_rate_pct,

        FIRST_VALUE(profile_entry_rate_pct) OVER exposure_window AS
            baseline_profile_entry_rate_pct,

        FIRST_VALUE(negative_feedback_rate_pct) OVER exposure_window AS
            baseline_negative_feedback_rate_pct,

        FIRST_VALUE(excess_playback_rate_pct) OVER exposure_window AS
            baseline_excess_playback_rate_pct

    FROM
        secondary_engagement_by_surface_exposure

    WINDOW exposure_window AS (
        PARTITION BY tab
        ORDER BY exposure_order
    )
)

SELECT
    tab,
    daily_creator_exposure_group,
    exposure_order,
    total_interactions,
    distinct_users,
    eligible_interactions,
    total_negative_feedback,

    -- Like rate
    ROUND(
        like_rate_pct, 4
    ) AS like_rate_pct,
    ROUND(
        like_rate_pct - baseline_like_rate_pct, 4
    ) AS like_rate_change_pp,
    ROUND(
        (like_rate_pct - baseline_like_rate_pct) * 100.0 /
        NULLIF(baseline_like_rate_pct, 0), 4
    ) AS like_rate_change_pct,

    -- Follow rate
    ROUND(
        follow_rate_pct, 4
    ) AS follow_rate_pct,
    ROUND(
        follow_rate_pct - baseline_follow_rate_pct, 4
    ) AS follow_rate_change_pp,
    ROUND(
        (follow_rate_pct - baseline_follow_rate_pct) * 100.0 /
        NULLIF(baseline_follow_rate_pct, 0), 4
    ) AS follow_rate_change_pct,

    -- Comment rate
    ROUND(
        comment_rate_pct, 4
    ) AS comment_rate_pct,
    ROUND(
        comment_rate_pct - baseline_comment_rate_pct, 4
    ) AS comment_rate_change_pp,
    ROUND(
        (comment_rate_pct - baseline_comment_rate_pct) * 100.0 /
        NULLIF(baseline_comment_rate_pct, 0), 4
    ) AS comment_rate_change_pct,

    -- Forward rate
    ROUND(
        forward_rate_pct, 4
    ) AS forward_rate_pct,
    ROUND(
        forward_rate_pct - baseline_forward_rate_pct, 4
    ) AS forward_rate_change_pp,
    ROUND(
        (forward_rate_pct - baseline_forward_rate_pct) * 100.0 /
        NULLIF(baseline_forward_rate_pct, 0), 4
    ) AS forward_rate_change_pct,

    -- Profile entry rate
    ROUND(
        profile_entry_rate_pct, 4
    ) AS profile_entry_rate_pct,
    ROUND(
        profile_entry_rate_pct - baseline_profile_entry_rate_pct, 4
    ) AS profile_entry_rate_change_pp,
    ROUND(
        (profile_entry_rate_pct - baseline_profile_entry_rate_pct)
        * 100.0 /
        NULLIF(baseline_profile_entry_rate_pct, 0), 4
    ) AS profile_entry_rate_change_pct,

    -- Negative feedback rate
    ROUND(
        negative_feedback_rate_pct, 4
    ) AS negative_feedback_rate_pct,
    ROUND(
        negative_feedback_rate_pct - baseline_negative_feedback_rate_pct, 4
    ) AS negative_feedback_rate_change_pp,
    ROUND(
        (negative_feedback_rate_pct - baseline_negative_feedback_rate_pct)
        * 100.0 /
        NULLIF(baseline_negative_feedback_rate_pct, 0), 4
    ) AS negative_feedback_rate_change_pct,

    -- Excess playback rate
    ROUND(
        excess_playback_rate_pct, 4
    ) AS excess_playback_rate_pct,
    ROUND(
        excess_playback_rate_pct - baseline_excess_playback_rate_pct, 4
    ) AS excess_playback_rate_change_pp,
    ROUND(
        (excess_playback_rate_pct - baseline_excess_playback_rate_pct)
        * 100.0 /
        NULLIF(baseline_excess_playback_rate_pct, 0), 4
    ) AS excess_playback_rate_change_pct

FROM
    surface_secondary_engagement_baseline
ORDER BY
    tab,
    exposure_order;

-- Within Tab 0, negative feedback increased by 546.99% at 6-10 exposures relative to its first-exposure baseline.
-- Tab 1 exhibited consistently declining like rates, while Tab 4 recorded a 260.95% increase in like rate alongside at 62.45% decline in excess playback at 11+ exposures
-- Relative changes involving low-frequency events should be interpreted alongside underlying event counts. 

-- 2.5 Comparison of Engagement Patterns Across Major Recommendation Surfaces

-- How do primary and secondary engagement patterns differ across major recommendation surfaces as repeated daily creator exposure increases?
-- The analysis focuses on Tab 0, 1 and 4, which collectively account for approximately 94.88% of interaction records. 
CREATE OR REPLACE VIEW major_surface_engagement_comparison AS
WITH combined_surface_engagement AS(
	SELECT 
		p.tab, 
		p.daily_creator_exposure_group,
		p.exposure_order,
		p.total_interactions,
		p.distinct_users,
		p.eligible_interactions,
		p.watch_time_eligibility_pct,
		s.total_negative_feedback,

		-- Primary engagement metrics
		p.click_rate_pct,
		p.long_view_rate_pct,
		p.avg_capped_watch_time_pct,
		p.median_capped_watch_time_pct,

		-- Seoncary engagement metrics
		s.like_rate_pct,
		s.follow_rate_pct,
		s.comment_rate_pct,
		s.forward_rate_pct,
		s.profile_entry_rate_pct,
		s.negative_feedback_rate_pct,
		s.excess_playback_rate_pct

	FROM 
		primary_engagement_by_surface_exposure p 
	INNER JOIN
		secondary_engagement_by_surface_exposure s
	ON
		p.tab= s.tab
		AND p.daily_creator_exposure_group= 
			s.daily_creator_exposure_group
	WHERE
		p.tab IN (0,1,4)
),

surface_engagement_baselines AS(
	SELECT 
		*, 
		FIRST_VALUE(click_rate_pct) OVER exposure_window AS
			baseline_click_rate_pct,

		FIRST_VALUE(long_view_rate_pct) OVER exposure_window AS
            baseline_long_view_rate_pct,

        FIRST_VALUE(avg_capped_watch_time_pct) OVER exposure_window AS
            baseline_avg_capped_watch_time_pct,

        FIRST_VALUE(like_rate_pct) OVER exposure_window AS
            baseline_like_rate_pct,

        FIRST_VALUE(negative_feedback_rate_pct) OVER exposure_window AS
            baseline_negative_feedback_rate_pct
	FROM
		combined_surface_engagement

	WINDOW exposure_window AS(
		PARTITION BY tab
		ORDER BY exposure_order
	)
)

SELECT
	-- Grouping and sample size
    tab,
    daily_creator_exposure_group,
    exposure_order,
    total_interactions,
    distinct_users,
    eligible_interactions,
    watch_time_eligibility_pct,
    total_negative_feedback,

    -- Primary engagement metrics
    click_rate_pct,
    long_view_rate_pct,
    avg_capped_watch_time_pct,
    median_capped_watch_time_pct,

    -- Secondary engagement metrics
    like_rate_pct,
    follow_rate_pct,
    comment_rate_pct,
    forward_rate_pct,
    profile_entry_rate_pct,
    negative_feedback_rate_pct,
    excess_playback_rate_pct,

    -- Percentage-point changes relative to first exposure
    click_rate_pct - baseline_click_rate_pct AS
        click_rate_change_pp,

    long_view_rate_pct - baseline_long_view_rate_pct AS
        long_view_rate_change_pp,

    avg_capped_watch_time_pct - baseline_avg_capped_watch_time_pct AS
        avg_watch_time_change_pp,

    like_rate_pct - baseline_like_rate_pct AS
        like_rate_change_pp,

    negative_feedback_rate_pct - baseline_negative_feedback_rate_pct AS
        negative_feedback_rate_change_pp

FROM
    surface_engagement_baselines;


SELECT
    tab,
    daily_creator_exposure_group,
    exposure_order,
    total_interactions,
    distinct_users,
    eligible_interactions,
    ROUND(watch_time_eligibility_pct, 4) AS
        watch_time_eligibility_pct,
    total_negative_feedback,

    -- Primary engagement metrics
    ROUND(click_rate_pct, 4) AS
        click_rate_pct,
    ROUND(long_view_rate_pct, 4) AS
        long_view_rate_pct,
    ROUND(avg_capped_watch_time_pct, 4) AS
        avg_capped_watch_time_pct,
    ROUND(median_capped_watch_time_pct, 4) AS
        median_capped_watch_time_pct,

    -- Secondary engagement metrics
    ROUND(like_rate_pct, 4) AS
        like_rate_pct,
    ROUND(follow_rate_pct, 4) AS
        follow_rate_pct,
    ROUND(comment_rate_pct, 4) AS
        comment_rate_pct,
    ROUND(forward_rate_pct, 4) AS
        forward_rate_pct,
    ROUND(profile_entry_rate_pct, 4) AS
        profile_entry_rate_pct,
    ROUND(negative_feedback_rate_pct, 4) AS
        negative_feedback_rate_pct,
    ROUND(excess_playback_rate_pct, 4) AS
        excess_playback_rate_pct,

    -- Percentage-point changes
    ROUND(click_rate_change_pp, 4) AS
        click_rate_change_pp,
    ROUND(long_view_rate_change_pp, 4) AS
        long_view_rate_change_pp,
    ROUND(avg_watch_time_change_pp, 4) AS
        avg_watch_time_change_pp,
    ROUND(like_rate_change_pp, 4) AS
        like_rate_change_pp,
    ROUND(negative_feedback_rate_change_pp, 4) AS
        negative_feedback_rate_change_pp

FROM
    major_surface_engagement_comparison
ORDER BY
    exposure_order,
    tab;

-- Engagement patterns differed substantially across the three major recommendation surfaces.
-- Tab 0 exhibited the largest increase in negative feedback, while Tab 4 exhibited the largest percentage-point declines in click rate, 
--		long-view rate and average capped watch time.
-- Tab 1 maintained comparatively stable click rates despite declining like rates and consumption depth.

-- 2.5.1 Validating consolidated surface engagement metrics

SELECT 
	COUNT(*) AS
		total_records,
	COUNT(DISTINCT(tab, daily_creator_exposure_group)) AS
        distinct_surface_exposure_combinations,
    COUNT(DISTINCT tab) AS
        distinct_surfaces,
    COUNT(DISTINCT daily_creator_exposure_group) AS
        distinct_exposure_groups,
    SUM(total_interactions) AS
        total_interactions,
    SUM(eligible_interactions) AS
        total_eligible_interactions,
    SUM(total_negative_feedback) AS
        total_negative_feedback
FROM
    major_surface_engagement_comparison;

-- Validation confirmed that all 21 expected surface-exposure combinations were preserved without duplication.
-- Interaction volumes, watch-time eligibility counts and negative feeback totals reconciled with the source views.


-- 2.6 Consolidated Fidnings and Interpretation
------------------------------------------------------------------------------------------------------------------------------------------------------------------

-- 2.6.1 Overview of Surface-Specific Engagement Patterns
------------------------------------------------------------------------------------------------------------------------------------------------------------------

-- Recommendation surfaces exhibited substantial differences in baseline engagement and responses to repeated daily creator exposure.
-- Tabs 0, 1 and 4 collectively accounted for approximately 94.88% of all interaction records.
-- The engagement declines identified in Section 1 persisted within individual recommendation surfaces, although their magnitude and consistency varied considerably.

-- 2.6.2 Tab 0 - Increasing Negative Feedback
-- --------------------------------------------------------------------------------------------------------------------------------------------------------

-- Tab 0 exhibited the highest negative feedback rates among the three major recommendation surfaces.
-- Negative feedback increased from 0.2850% at first exposure to 1.8440% within the 6-10 exposure group, representing a relative increase of 546.99%.
-- Within the 6-10 exposure group, Tab 0 accounted for 34.81% of interactions but 98.92% of negative feedback events.
-- Tab 0 was consistently overrepresented in negative feedback across all exposure groups, suggesting that recommendation context may influence explicit negative engagement.


-- 2.6.3 Tab 1 - Declining Engagement Depth
-- --------------------------------------------------------------------------------------------------------------------------------------------------------

-- Tab 1 represented the largest recommendation surface, accounting for approximately 66.40% of all interactions.
-- At 11+ exposures, click and long-view rates declined by 1.95% and 4.76%, respectively, relative to first exposure.
-- However, average and median capped watch-time percentages declined by 17.47% and 48.20%, respectively.
-- Like rates also declined consistently, reaching 61.93% below the first-exposure baseline at 11+ exposures.
-- These findings suggest that relatively stable click rates may coexist with declining consumption depth and positive engagement.


-- 2.6.4 Tab 4 - Consistent Decline in Content Consumption
-- --------------------------------------------------------------------------------------------------------------------------------------------------------

-- Tab 4 exhibited the highest first-exposure click rate,long-view rate and capped watch-time percentages among the three major recommendation surfaces.
-- All four primary engagement metrics declined consistently across successive exposure groups.

-- At 11+ exposures, relative to first exposure:
-- Click rate declined by 26.03%.
-- Long-view rate declined by 38.85%.
-- Average capped watch-time percentage declined by 45.67%.
-- Median capped watch-time percentage declined by 79.70%.
-- Excess playback rate declined by 62.45%.

-- Conversely, the like rate increased by 260.95% at 11+ exposures relative to the first-exposure baseline.
-- This divergence suggests that explicit positive engagement and content consumption may respond differently to repeated creator exposure.

-- 2.6.5 Implications for Recommendation Fatigue
-- --------------------------------------------------------------------------------------------------------------------------------------------------------

-- The aggregate engagement patterns identified in Section 1 appear to reflect a combination of changing recommendation surface composition and within-surface engagement changes.

-- Three distinct patterns were observed:

-- 1. Increasing explicit negative feedback within Tab 0.

-- 2. Declining consumption depth and positive engagement within Tab 1 despite relatively stable click rates.

-- 3. Consistent deterioration in consumption metrics within Tab 4 alongside increased likes at high exposures.

-- These findings highlight the importance of evaluating recommendation fatigue through multiple engagement metrics and considering surface-specific recommendation strategies.
-- A uniform creator exposure limit across all recommendation surfaces may overlook differences in user behaviour and engagement outcomes.


-- 2.6.6 Analytical Limitations
-- --------------------------------------------------------------------------------------------------------------------------------------------------------

-- Exposure sequence:
-- Daily creator exposure numbers were calculated across all recommendation surfaces. 
-- Each interaction was subsequently associated with its corresponding recommendation surface.
-- Consequently, exposure numbers represent the overall daily user-creator exposure sequence rather than exposure frequency exclusively within an individual surface.

-- Sample size:
-- Higher exposure groups contained substantially fewer interactions, users and creators, increasing uncertainty around observed engagement rates.

-- Low-frequency events:
-- Relative changes in follows, comments, forwards and negative feedback may be sensitive to small event counts.

-- Recommendation context:
-- Differences in content selection, user intent, interface design and feedback availability may influence observed engagement behaviour across recommendation surfaces.

-- Causal interpretation:
-- Surface-specific comparisons remain observational.
-- User preferences, creator affinity, content characteristics and recommendation selection may contribute to the observed relationships.
-- These findings do not establish a causal relationship between repeated creator exposure and engagement decline.


-- 2.6.7 Implications for Subsequent Analysis
-- --------------------------------------------------------------------------------------------------------------------------------------------------------

-- The current analysis establishes that engagement patterns vary with both creator exposure frequency and recommendation surface.
-- However, interactions within the same exposure group may occur at substantially different time intervals.

-- Subsequent analysis will investigate whether the spacingbetween consecutive creator exposures is associated with:

-- 1. Changes in click and long-view rates.
-- 2. Changes in content consumption depth.
-- 3. Changes in positive and negative engagement.
-- 4. Differences in engagement across exposure frequencies.

-- This will help assess whether exposure timing provides additional insight into potential recommendation fatigue beyond exposure frequency alone.

-- ============================================================================
-- 3. Engagement Analysis Across Creator Exposure Intervals
-- ============================================================================

-- This section investigates the relationship between the time
-- elapsed since the previous same-day creator exposure and
-- subsequent user engagement.

-- First exposures are excluded because they have no preceding
-- same-day creator exposure from which to calculate an interval.

-- 3.1 Distribution of Repeated Creator Exposure Intervals

-- How are repeated creator exposures distributed across
-- different time intervals?

SELECT
    exposure_interval_group,

    CASE exposure_interval_group
        WHEN 'Under_5_minutes' THEN 1
        WHEN '5-30_minutes'    THEN 2
        WHEN '30mins_2_hours'  THEN 3
        WHEN '2-6hours'        THEN 4
        WHEN '6-12hours'       THEN 5
        WHEN '12+ hours'       THEN 6
    END AS interval_order,

    COUNT(*) AS
        total_interactions,

    COUNT(DISTINCT (
        user_id, author_id, interaction_date, time_ms
    )) AS distinct_exposure_occasions,

    COUNT(DISTINCT user_id) AS
        distinct_users,

    COUNT(DISTINCT author_id) AS
        distinct_creators,

    MIN(exposure_gap_minutes) AS
        minimum_interval_minutes,

    MAX(exposure_gap_minutes) AS
        maximum_interval_minutes,

    ROUND(
        AVG(exposure_gap_minutes), 4
    ) AS average_interval_minutes,

    ROUND(
        (PERCENTILE_CONT(0.50) WITHIN GROUP (
            ORDER BY exposure_gap_minutes
        ))::NUMERIC, 4
    ) AS median_interval_minutes,

    ROUND(
        COUNT(*) * 100.0 /
        SUM(COUNT(*)) OVER(), 4
    ) AS interaction_share_pct,

    SUM(watch_time_eligible) AS
        eligible_interactions,

    ROUND(
        AVG(watch_time_eligible) * 100.0, 4
    ) AS watch_time_eligibility_pct

FROM
    interactions_with_engagement_features

WHERE
    daily_creator_exposure_number > 1

GROUP BY
    exposure_interval_group

ORDER BY
    interval_order;
	

-- The 2-6 hour interval accounted for the largest share of repeated-exposure interactions (26.60%).
-- Approximately 49.73% of repeated-exposure interactions occurred between 30 minutes and 6 hours.
-- Watch-time eligibility declined consistently from 95.95% within the shortest interval to 93.98% within the longest. 

-- 3.2 Primary Engagement Across Creator Exposure Intervals 

-- How do primary engagement metrics vary with the time elapsed between consecutive same-day creator exposures?

CREATE OR REPLACE VIEW primary_engagement_by_exposure_interval AS
SELECT
	exposure_interval_group,

    CASE exposure_interval_group
        WHEN 'Under_5_minutes' THEN 1
        WHEN '5-30_minutes'    THEN 2
        WHEN '30mins_2_hours'  THEN 3
        WHEN '2-6hours'        THEN 4
        WHEN '6-12hours'       THEN 5
        WHEN '12+ hours'       THEN 6
    END AS interval_order,

	-- Sample size features

    COUNT(*) AS
        total_interactions,

    COUNT(DISTINCT (
        user_id, author_id, interaction_date, time_ms
    )) AS distinct_exposure_occasions,

    COUNT(DISTINCT user_id) AS
        distinct_users,

    COUNT(DISTINCT author_id) AS
        distinct_creators,

	SUM(watch_time_eligible) AS
		eligible_interactions, 

	AVG(watch_time_eligible) * 100.0 AS
		watch_time_eligibility_pct, 

	-- Primary engagement metrics

	AVG(is_click) * 100.0 AS
		click_rate_pct, 

	AVG(long_view) * 100.0 AS
		long_view_rate_pct, 

	AVG(watch_time_ratio_capped) * 100.0 AS
		avg_capped_watch_time_pct, 

	(PERCENTILE_CONT (0.50) WITHIN GROUP (
		ORDER BY watch_time_ratio_capped
	)) :: NUMERIC * 100.0 AS
		median_capped_watch_time_pct

FROM 
	interactions_with_engagement_features

WHERE 
	daily_creator_exposure_number > 1

GROUP BY 
	exposure_interval_group;

SELECT
	exposure_interval_group,
	interval_order,
	total_interactions, 
	distinct_exposure_occasions,
	distinct_users,
	distinct_creators,
	eligible_interactions,
	ROUND(
		watch_time_eligibility_pct, 4
	)AS watch_time_eligibility_pct, 
	ROUND(
		click_rate_pct, 4
	)AS click_rate_pct, 
	ROUND(
		long_view_rate_pct, 4
	)AS long_view_rate_pct, 
	ROUND(
		avg_capped_watch_time_pct, 4
	)AS avg_capped_watch_time_pct,
	ROUND(
		median_capped_watch_time_pct, 4
	)AS median_capped_watch_time_pct
FROM
	primary_engagement_by_exposure_interval
ORDER BY 
	interval_order;

-- Click rate, long-view rate and average capped watch-time percentage increased consistently across successive exposure intervals.
-- The 12+ hour interval exhibited the highest values across all four primary engagement metrics, while exposure occuring within five minutes exhibited the lowest.

-- 3.3 Primary Engagement Changes Relative to the Shortest Exposure Interval 

-- How do primary engagement metrics change relative to repeated creator exposures occuring within five minutes?
-- FIRST_VALUE() establishes the shortest exposure interval as the reference group for engagement comparisons.

WITH interval_engagement_baseline AS (
    SELECT
        *,
        FIRST_VALUE(click_rate_pct) OVER interval_window AS
            baseline_click_rate_pct,

        FIRST_VALUE(long_view_rate_pct) OVER interval_window AS
            baseline_long_view_rate_pct,

        FIRST_VALUE(avg_capped_watch_time_pct) OVER interval_window AS
            baseline_avg_capped_watch_time_pct,

        FIRST_VALUE(median_capped_watch_time_pct) OVER interval_window AS
            baseline_median_capped_watch_time_pct

    FROM
        primary_engagement_by_exposure_interval

    WINDOW interval_window AS (
        ORDER BY interval_order
    )
)

SELECT
    exposure_interval_group,
    interval_order,
    total_interactions,
    distinct_users,
    eligible_interactions,

    ROUND(
        watch_time_eligibility_pct, 4
    ) AS watch_time_eligibility_pct,

    -- Click rate
    ROUND(
        click_rate_pct, 4
    ) AS click_rate_pct,
    ROUND(
        click_rate_pct - baseline_click_rate_pct, 4
    ) AS click_rate_change_pp,
    ROUND(
        (click_rate_pct - baseline_click_rate_pct) * 100.0 /
        NULLIF(baseline_click_rate_pct, 0), 4
    ) AS click_rate_change_pct,

    -- Long-view rate
    ROUND(
        long_view_rate_pct, 4
    ) AS long_view_rate_pct,
    ROUND(
        long_view_rate_pct - baseline_long_view_rate_pct, 4
    ) AS long_view_rate_change_pp,
    ROUND(
        (long_view_rate_pct - baseline_long_view_rate_pct) * 100.0 /
        NULLIF(baseline_long_view_rate_pct, 0), 4
    ) AS long_view_rate_change_pct,

    -- Average capped watch time
    ROUND(
        avg_capped_watch_time_pct, 4
    ) AS avg_capped_watch_time_pct,
    ROUND(
        avg_capped_watch_time_pct - baseline_avg_capped_watch_time_pct, 4
    ) AS avg_watch_time_change_pp,
    ROUND(
        (avg_capped_watch_time_pct - baseline_avg_capped_watch_time_pct)
        * 100.0 /
        NULLIF(baseline_avg_capped_watch_time_pct, 0), 4
    ) AS avg_watch_time_change_pct,

    -- Median capped watch time
    ROUND(
        median_capped_watch_time_pct, 4
    ) AS median_capped_watch_time_pct,
    ROUND(
        median_capped_watch_time_pct - baseline_median_capped_watch_time_pct, 4
    ) AS median_watch_time_change_pp,
    ROUND(
        (median_capped_watch_time_pct - baseline_median_capped_watch_time_pct)
        * 100.0 /
        NULLIF(baseline_median_capped_watch_time_pct, 0), 4
    ) AS median_watch_time_change_pct

FROM
    interval_engagement_baseline

ORDER BY
    interval_order;

-- Relative to exposures occurring within five minutes, the 12+ hour interval exhibited a 36.65% increase in click rate, an 82.19% increase in long-view rate and 
--  a 97.59% increase in average capped watch time. 
-- Substantial engagement improvements were already observed within the 5-30 minute interval. 
-- Relative median watch-time changes were undefined due to zero-valued baseline.

-- 3.3.1 Zero Playback Distribution Across Exposure Intervals 

-- Are shorter creator exposure intervals associated with a higher proportion of zero-playback interactions?
-- Playback rates are calculated using eligible watch-time interactions to maintain consistency with watch-time metrics

WITH playback_distribution AS (
	SELECT
		exposure_interval_group,
		
		CASE exposure_interval_group
        WHEN 'Under_5_minutes' THEN 1
        WHEN '5-30_minutes'    THEN 2
        WHEN '30mins_2_hours'  THEN 3
        WHEN '2-6hours'        THEN 4
        WHEN '6-12hours'       THEN 5
        WHEN '12+ hours'       THEN 6
  	  	END AS interval_order,

		COUNT(*) AS
			total_interactions, 

		COUNT(DISTINCT user_id) AS
			distinct_users, 

		SUM (watch_time_eligible) AS
			eligible_interactions,

		COUNT(*) FILTER(
			WHERE watch_time_eligible = 1
			AND play_time_ms = 0
		)AS zero_playback_interactions,

		COUNT(*) FILTER(
			WHERE watch_time_eligible = 1
			AND play_time_ms > 0
		)AS positive_playback_interactions,
		(PERCENTILE_CONT(0.50) WITHIN GROUP(
			ORDER BY watch_time_ratio_capped
	     )) :: NUMERIC * 100.0 AS
		median_capped_watch_time_pct
		

FROM 
	interactions_with_engagement_features
WHERE
	daily_creator_exposure_number > 1
GROUP BY 
	exposure_interval_group
ORDER BY 
	interval_order
)

SELECT 
	*,
	ROUND(
		zero_playback_interactions * 100.0 /
			NULLIF(eligible_interactions, 0), 4
	)AS zero_playback_rate_pct, 
	ROUND(
		positive_playback_interactions * 100.0 /
			NULLIF(eligible_interactions, 0), 4
	)AS zero_playback_rate_pct,
	median_capped_watch_time_pct
	
FROM
	playback_distribution;

-- The under-five-minute interval recorded a zero-playback rate of 56.03%, explaining its zero median watch-time ratio.
-- Zero playback declined by 29.10 percentage points within the 5-30 minute interval and remained below 29% across all subsequent exposure intervals.

-- 3.4 Secondary Engagement Across Creator Exposure Intervals

-- How do secondary engagement metrics, negative feedbacka and playback behaviour vary across creator exposure intervals?

CREATE OR REPLACE VIEW secondary_engagement_by_exposure_interval AS
SELECT
	exposure_interval_group,
	CASE exposure_interval_group
        WHEN 'Under_5_minutes' THEN 1
        WHEN '5-30_minutes'    THEN 2
        WHEN '30mins_2_hours'  THEN 3
        WHEN '2-6hours'        THEN 4
        WHEN '6-12hours'       THEN 5
        WHEN '12+ hours'       THEN 6
  	  	END AS interval_order,

	-- Grouping and sample size
    COUNT(*) AS
        total_interactions,

    COUNT(DISTINCT (
        user_id, author_id, interaction_date, time_ms
    )) AS distinct_exposure_occasions,

    COUNT(DISTINCT user_id) AS
        distinct_users,

    COUNT(DISTINCT author_id) AS
        distinct_creators,

    SUM(watch_time_eligible) AS
        eligible_interactions,

    -- Positive engagement metrics
    AVG(is_like) * 100.0 AS
        like_rate_pct,

    AVG(is_follow) * 100.0 AS
        follow_rate_pct,

    AVG(is_comment) * 100.0 AS
        comment_rate_pct,

    AVG(is_forward) * 100.0 AS
        forward_rate_pct,

    AVG(is_profile_enter) * 100.0 AS
        profile_entry_rate_pct,

    -- Negative engagement metrics
    SUM(is_hate) AS
        total_negative_feedback,

    AVG(is_hate) * 100.0 AS
        negative_feedback_rate_pct,

    -- Playback behaviour metrics
    AVG(is_excess_playback) * 100.0 AS
        excess_playback_rate_pct,

    COUNT(*) FILTER (
        WHERE watch_time_eligible = 1
        AND play_time_ms = 0
    ) * 100.0 /
    NULLIF(SUM(watch_time_eligible), 0) AS
        zero_playback_rate_pct

FROM
    interactions_with_engagement_features

WHERE
    daily_creator_exposure_number > 1

GROUP BY
    exposure_interval_group;



-- Displaying query
SELECT
    exposure_interval_group,
    interval_order,
    total_interactions,
    distinct_exposure_occasions,
    distinct_users,
    distinct_creators,
    eligible_interactions,

    -- Positive engagement metrics
    ROUND(like_rate_pct, 4) AS
        like_rate_pct,

    ROUND(follow_rate_pct, 4) AS
        follow_rate_pct,

    ROUND(comment_rate_pct, 4) AS
        comment_rate_pct,

    ROUND(forward_rate_pct, 4) AS
        forward_rate_pct,

    ROUND(profile_entry_rate_pct, 4) AS
        profile_entry_rate_pct,

    -- Negative engagement metrics
    total_negative_feedback,

    ROUND(negative_feedback_rate_pct, 4) AS
        negative_feedback_rate_pct,

    -- Playback behaviour metrics
    ROUND(excess_playback_rate_pct, 4) AS
        excess_playback_rate_pct,

    ROUND(zero_playback_rate_pct, 4) AS
        zero_playback_rate_pct

FROM
    secondary_engagement_by_exposure_interval

ORDER BY
    interval_order;

-- Excess playback increased consistently from 7.55% to 16.09% across successive exposure intervals.
-- Like, comment and profile entry rates generally increased with longer exposure intervals.
-- Negative feedback exhibited a nonlinear relationship, peaking at 0.3282% within the 30-minute-to-2-hour interval.


-- 3.5 Secondary Engagement Changes Relative to the Shortest Exposure Interval

-- How do secondary engagement metrics and playback behaviours change relative to repeated creator exposures occuring within five minutes?

WITH interval_secondary_engagement_baseline AS (
    SELECT
        *,
        FIRST_VALUE(like_rate_pct) OVER interval_window AS
            baseline_like_rate_pct,

        FIRST_VALUE(follow_rate_pct) OVER interval_window AS
            baseline_follow_rate_pct,

        FIRST_VALUE(comment_rate_pct) OVER interval_window AS
            baseline_comment_rate_pct,

        FIRST_VALUE(forward_rate_pct) OVER interval_window AS
            baseline_forward_rate_pct,

        FIRST_VALUE(profile_entry_rate_pct) OVER interval_window AS
            baseline_profile_entry_rate_pct,

        FIRST_VALUE(negative_feedback_rate_pct) OVER interval_window AS
            baseline_negative_feedback_rate_pct,

        FIRST_VALUE(excess_playback_rate_pct) OVER interval_window AS
            baseline_excess_playback_rate_pct,

        FIRST_VALUE(zero_playback_rate_pct) OVER interval_window AS
            baseline_zero_playback_rate_pct

    FROM
        secondary_engagement_by_exposure_interval

    WINDOW interval_window AS (
        ORDER BY interval_order
    )
)

SELECT
    -- Grouping and sample size
    exposure_interval_group,
    interval_order,
    total_interactions,
    distinct_users,
    eligible_interactions,

    ROUND(
        eligible_interactions * 100.0 /
        NULLIF(total_interactions, 0), 4
    ) AS watch_time_eligibility_pct,

    total_negative_feedback,

    -- Like rate
    ROUND(
        like_rate_pct, 4
    ) AS like_rate_pct,
    ROUND(
        like_rate_pct - baseline_like_rate_pct, 4
    ) AS like_rate_change_pp,
    ROUND(
        (like_rate_pct - baseline_like_rate_pct) * 100.0 /
        NULLIF(baseline_like_rate_pct, 0), 4
    ) AS like_rate_change_pct,

    -- Follow rate
    ROUND(
        follow_rate_pct, 4
    ) AS follow_rate_pct,
    ROUND(
        follow_rate_pct - baseline_follow_rate_pct, 4
    ) AS follow_rate_change_pp,
    ROUND(
        (follow_rate_pct - baseline_follow_rate_pct) * 100.0 /
        NULLIF(baseline_follow_rate_pct, 0), 4
    ) AS follow_rate_change_pct,

    -- Comment rate
    ROUND(
        comment_rate_pct, 4
    ) AS comment_rate_pct,
    ROUND(
        comment_rate_pct - baseline_comment_rate_pct, 4
    ) AS comment_rate_change_pp,
    ROUND(
        (comment_rate_pct - baseline_comment_rate_pct) * 100.0 /
        NULLIF(baseline_comment_rate_pct, 0), 4
    ) AS comment_rate_change_pct,

    -- Forward rate
    ROUND(
        forward_rate_pct, 4
    ) AS forward_rate_pct,
    ROUND(
        forward_rate_pct - baseline_forward_rate_pct, 4
    ) AS forward_rate_change_pp,
    ROUND(
        (forward_rate_pct - baseline_forward_rate_pct) * 100.0 /
        NULLIF(baseline_forward_rate_pct, 0), 4
    ) AS forward_rate_change_pct,

    -- Profile entry rate
    ROUND(
        profile_entry_rate_pct, 4
    ) AS profile_entry_rate_pct,
    ROUND(
        profile_entry_rate_pct - baseline_profile_entry_rate_pct, 4
    ) AS profile_entry_rate_change_pp,
    ROUND(
        (profile_entry_rate_pct - baseline_profile_entry_rate_pct)
        * 100.0 /
        NULLIF(baseline_profile_entry_rate_pct, 0), 4
    ) AS profile_entry_rate_change_pct,

    -- Negative feedback rate
    ROUND(
        negative_feedback_rate_pct, 4
    ) AS negative_feedback_rate_pct,
    ROUND(
        negative_feedback_rate_pct - baseline_negative_feedback_rate_pct, 4
    ) AS negative_feedback_rate_change_pp,
    ROUND(
        (negative_feedback_rate_pct - baseline_negative_feedback_rate_pct)
        * 100.0 /
        NULLIF(baseline_negative_feedback_rate_pct, 0), 4
    ) AS negative_feedback_rate_change_pct,

    -- Excess playback rate
    ROUND(
        excess_playback_rate_pct, 4
    ) AS excess_playback_rate_pct,
    ROUND(
        excess_playback_rate_pct - baseline_excess_playback_rate_pct, 4
    ) AS excess_playback_rate_change_pp,
    ROUND(
        (excess_playback_rate_pct - baseline_excess_playback_rate_pct)
        * 100.0 /
        NULLIF(baseline_excess_playback_rate_pct, 0), 4
    ) AS excess_playback_rate_change_pct,

    -- Zero playback rate
    ROUND(
        zero_playback_rate_pct, 4
    ) AS zero_playback_rate_pct,
    ROUND(
        zero_playback_rate_pct - baseline_zero_playback_rate_pct, 4
    ) AS zero_playback_rate_change_pp,
    ROUND(
        (zero_playback_rate_pct - baseline_zero_playback_rate_pct)
        * 100.0 /
        NULLIF(baseline_zero_playback_rate_pct, 0), 4
    ) AS zero_playback_rate_change_pct

FROM
    interval_secondary_engagement_baseline

ORDER BY
    interval_order;

-- Relative to the shortest exposure interval, the 12+ hour interval exhibited a 113.27% increase in excess playback and a 55.40% decrease in zero playback.
-- Negative feedback peaked within the 30-minute-to-2-hour interval, increasing by 66.75% relative to baseline, before declining across subsequent intervals.
-- Follow rates remained below baseline across all longer exposure intervals. 


-- Analytical hypothesis: 

-- The nonlinear relationship between exposure intervals and negative feedback may partially reflect differences in recommendation surface composition and user intent.
-- Repeated creator exposure may produce different engagement responses depending on the context in whhich content is encountered. 

-- This hypothesis will be investigated through subsequent surface-specific exposure interval analysis. 


-- 3.6 Recommendation Surface Composition Across Exposure Intervals

-- Does recommendation surface composition vary across exposure intervals, potentially contributing to the nonlinear relationship between exposure timing and negative feedback?
-- Surface representation within each interval is compared with its overall share of repeated-exposure interactions.


WITH interval_surface_distribution AS (
    SELECT
        exposure_interval_group,

        CASE exposure_interval_group
            WHEN 'Under_5_minutes' THEN 1
            WHEN '5-30_minutes'    THEN 2
            WHEN '30mins_2_hours'  THEN 3
            WHEN '2-6hours'        THEN 4
            WHEN '6-12hours'       THEN 5
            WHEN '12+ hours'       THEN 6
        END AS interval_order,

        tab,

        COUNT(*) AS
            total_interactions,

        COUNT(DISTINCT user_id) AS
            distinct_users,

        COUNT(DISTINCT author_id) AS
            distinct_creators,

        SUM(COUNT(*)) OVER (
            PARTITION BY exposure_interval_group
        ) AS total_interval_interactions,

        COUNT(*) * 100.0 /
        NULLIF(
            SUM(COUNT(*)) OVER (
                PARTITION BY exposure_interval_group
            ), 0
        ) AS surface_share_pct,

        SUM(COUNT(*)) OVER (
            PARTITION BY tab
        ) * 100.0 /
        NULLIF(
            SUM(COUNT(*)) OVER (), 0
        ) AS overall_surface_share_pct

    FROM
        interactions_with_engagement_features

    WHERE
        daily_creator_exposure_number > 1
        AND tab IS NOT NULL

    GROUP BY
        exposure_interval_group,
        tab
)

SELECT
    exposure_interval_group,
    interval_order,
    tab,
    total_interactions,
    distinct_users,
    distinct_creators,
    total_interval_interactions,

    ROUND(
        surface_share_pct, 4
    ) AS surface_share_pct,

    ROUND(
        overall_surface_share_pct, 4
    ) AS overall_surface_share_pct,

    ROUND(
        surface_share_pct - overall_surface_share_pct, 4
    ) AS surface_share_gap_pp

FROM
    interval_surface_distribution

ORDER BY
    interval_order,
    surface_share_pct DESC;

-- Tab 0 was substantially overrepresented within the under-five-minute interval, accounting for 47.96% of interactions compared with its overall share of 26.70%.
-- Within the 30-minute-to-2-hour interval, Tab 0 exceeded its overall representation by only 0.35 percentage points. 
-- Further within-surface analysis is required to investigate the observed negative feedback and zero-playback patterns. 

-- 3.6.1 Contribution of Recommendation Surfaces to Negative Feedback Across Exposure Intervals

-- Do certain recommendation surfaces contribute disproportionately to negative feedback within specific creator exposure intervals?


WITH interval_surface_feedback_totals AS (
    SELECT
        exposure_interval_group,

        CASE exposure_interval_group
            WHEN 'Under_5_minutes' THEN 1
            WHEN '5-30_minutes'    THEN 2
            WHEN '30mins_2_hours'  THEN 3
            WHEN '2-6hours'        THEN 4
            WHEN '6-12hours'       THEN 5
            WHEN '12+ hours'       THEN 6
        END AS interval_order,

        tab,

        COUNT(*) AS
            total_interactions,

        COUNT(DISTINCT user_id) AS
            distinct_users,

        SUM(is_hate) AS
            total_negative_feedback,

        AVG(is_hate) * 100.0 AS
            negative_feedback_rate_pct,

        SUM(COUNT(*)) OVER interval_window AS
            total_interval_interactions,

        SUM(SUM(is_hate)) OVER interval_window AS
            total_interval_negative_feedback

    FROM
        interactions_with_engagement_features

    WHERE
        daily_creator_exposure_number > 1
        AND tab IS NOT NULL

    GROUP BY
        exposure_interval_group,
        tab

    WINDOW interval_window AS (
        PARTITION BY exposure_interval_group
    )
),

interval_surface_feedback_shares AS (
    SELECT
        *,

        total_interactions * 100.0 /
        NULLIF(total_interval_interactions, 0) AS
            interaction_share_pct,

        total_negative_feedback * 100.0 /
        NULLIF(total_interval_negative_feedback, 0) AS
            negative_feedback_share_pct

    FROM
        interval_surface_feedback_totals
)

SELECT
    exposure_interval_group,
    interval_order,
    tab,
    total_interactions,
    distinct_users,
    total_interval_interactions,
    total_negative_feedback,
    total_interval_negative_feedback,

    ROUND(
        negative_feedback_rate_pct, 4
    ) AS negative_feedback_rate_pct,

    ROUND(
        interaction_share_pct, 4
    ) AS interaction_share_pct,

    ROUND(
        negative_feedback_share_pct, 4
    ) AS negative_feedback_share_pct,

    ROUND(
        negative_feedback_share_pct - interaction_share_pct, 4
    ) AS negative_feedback_share_gap_pp

FROM
    interval_surface_feedback_shares

ORDER BY
    interval_order,
    negative_feedback_share_pct DESC,
    tab;

-- Tab 0 accounted for 714 of 752 negative feedback events within the 30-minute-to-2-hour interval, representing 94.95% of negative feedback despite accounting for only 27.05% of interaction.
-- The negative feedback rate within Tab 0 itself peaked at 1.1519% during the same interval, indicating that surface composition alone cannot explain that pattern. 

-- 3.6.2 Within-Surface Engagement Across Creator Exposure Intervals 

-- Do engagement, negative feedback and playback patterns across exposure intervals persist within individual recommendation surfaces?
-- Particular attention is given to zero playback within five minutes and negative feedback within 30 minutes to two hours. 


CREATE OR REPLACE VIEW engagement_by_surface_interval AS

SELECT
    exposure_interval_group,

    CASE exposure_interval_group
        WHEN 'Under_5_minutes' THEN 1
        WHEN '5-30_minutes'    THEN 2
        WHEN '30mins_2_hours'  THEN 3
        WHEN '2-6hours'        THEN 4
        WHEN '6-12hours'       THEN 5
        WHEN '12+ hours'       THEN 6
    END AS interval_order,

    tab,

    -- Grouping and sample size
    COUNT(*) AS
        total_interactions,

    COUNT(DISTINCT (
        user_id, author_id, interaction_date, time_ms
    )) AS distinct_exposure_occasions,

    COUNT(DISTINCT user_id) AS
        distinct_users,

    COUNT(DISTINCT author_id) AS
        distinct_creators,

    SUM(watch_time_eligible) AS
        eligible_interactions,

    AVG(watch_time_eligible) * 100.0 AS
        watch_time_eligibility_pct,

    -- Primary engagement metrics
    AVG(is_click) * 100.0 AS
        click_rate_pct,

    AVG(long_view) * 100.0 AS
        long_view_rate_pct,

    AVG(watch_time_ratio_capped) * 100.0 AS
        avg_capped_watch_time_pct,

    (PERCENTILE_CONT(0.50) WITHIN GROUP (
        ORDER BY watch_time_ratio_capped
    ))::NUMERIC * 100.0 AS
        median_capped_watch_time_pct,

    -- Negative feedback metrics
    SUM(is_hate) AS
        total_negative_feedback,

    AVG(is_hate) * 100.0 AS
        negative_feedback_rate_pct,

    -- Playback behaviour metrics
    COUNT(*) FILTER (
        WHERE watch_time_eligible = 1
        AND play_time_ms = 0
    ) AS zero_playback_interactions,

    COUNT(*) FILTER (
        WHERE watch_time_eligible = 1
        AND play_time_ms = 0
    ) * 100.0 /
    NULLIF(SUM(watch_time_eligible), 0) AS
        zero_playback_rate_pct,

    AVG(is_excess_playback) * 100.0 AS
        excess_playback_rate_pct

FROM
    interactions_with_engagement_features

WHERE
    daily_creator_exposure_number > 1
    AND tab IS NOT NULL

GROUP BY
    exposure_interval_group,
    tab;


SELECT
    tab,
    exposure_interval_group,
    interval_order,
    total_interactions,
    distinct_exposure_occasions,
    distinct_users,
    distinct_creators,
    eligible_interactions,

    ROUND(watch_time_eligibility_pct, 4) AS
        watch_time_eligibility_pct,

    -- Primary engagement metrics
    ROUND(click_rate_pct, 4) AS
        click_rate_pct,

    ROUND(long_view_rate_pct, 4) AS
        long_view_rate_pct,

    ROUND(avg_capped_watch_time_pct, 4) AS
        avg_capped_watch_time_pct,

    ROUND(median_capped_watch_time_pct, 4) AS
        median_capped_watch_time_pct,

    -- Negative feedback metrics
    total_negative_feedback,

    ROUND(negative_feedback_rate_pct, 4) AS
        negative_feedback_rate_pct,

    -- Playback behaviour metrics
    zero_playback_interactions,

    ROUND(zero_playback_rate_pct, 4) AS
        zero_playback_rate_pct,

    ROUND(excess_playback_rate_pct, 4) AS
        excess_playback_rate_pct

FROM
    engagement_by_surface_interval

ORDER BY
    tab,
    interval_order;

-- Tab 0 exhibited consistently high zero-playback rates across all exposure intervals and contributed 74.90% of zero-playback interactions within five minutes. 
-- Average capped watch time increased consistently across successive exposure intervals within Tabs 1 and 4. 
-- The negative feedback peak within the 30-minute-to-2-hour interval reamined particularly concentrated within Tab 0. 


-- 3.6.3 Surface-Standarized Zero Playback Comparison

-- To what extent can differences in recommendation surface composition account  for the elevated zero-playback rate observed within five mintes?
-- Direct standarization is applied using the eligible interaction distribution of the 5-30 mibute interval as the reference population.

WITH reference_surface_weights AS(
	SELECT 
		tab, 
		
		eligible_interactions AS
			reference_eligible_interactions, 
		
		SUM(eligible_interactions) OVER() AS
			total_reference_eligible_interactions, 

		COUNT(*) OVER() AS
			reference_surface_count,

		eligible_interactions * 1.0 / 
		 NULLIF (SUM(eligible_interactions) OVER(), 0
		) AS reference_surface_weight

	FROM 
		engagement_by_surface_interval

	WHERE
		exposure_interval_group = '5-30_minutes'
		AND eligible_interactions > 0
),

weighted_playback_rates AS(
	SELECT
		e.exposure_interval_group,
		e.interval_order, 
		e.tab,
		e.eligible_interactions, 
		e.zero_playback_interactions, 
		e.zero_playback_rate_pct, 
		r.reference_surface_count, 
		r.reference_surface_weight,

		e.zero_playback_rate_pct * 
			r.reference_surface_weight AS
		weighted_zero_playback_rate

	FROM 
		engagement_by_surface_interval AS e
	LEFT JOIN
		reference_surface_weights as r
	ON
		e.tab= r.tab

	WHERE
		e.exposure_interval_group IN (
			'Under_5_minutes',
			'5-30_minutes'
		)
		AND e.eligible_interactions > 0
),
standardized_playback_rates AS(
	SELECT
        exposure_interval_group,
        interval_order,

        COUNT(DISTINCT tab) AS
            distinct_surfaces,

        SUM(eligible_interactions) AS
            eligible_interactions,

        SUM(zero_playback_interactions) AS
            zero_playback_interactions,

        SUM(zero_playback_interactions) * 100.0 /
        NULLIF(
            SUM(eligible_interactions), 0
        ) AS observed_zero_playback_rate_pct,

		CASE 
			WHEN COUNT(weighted_zero_playback_rate)= 
				MAX(reference_surface_count)
			THEN SUM(weighted_zero_playback_rate)
		END AS standardized_zero_playback_rate_pct

	FROM 
		weighted_playback_rates
	GROUP BY 
		exposure_interval_group,
		interval_order
)

SELECT
	exposure_interval_group,
    interval_order,
    distinct_surfaces,
    eligible_interactions,
    zero_playback_interactions,

    ROUND(
        observed_zero_playback_rate_pct, 4
    ) AS observed_zero_playback_rate_pct,

    ROUND(
        standardized_zero_playback_rate_pct, 4
    ) AS standardized_zero_playback_rate_pct,

    ROUND(
        observed_zero_playback_rate_pct -
        standardized_zero_playback_rate_pct, 4
    ) AS surface_composition_gap_pp

FROM
    standardized_playback_rates

ORDER BY
    interval_order;

-- The observed zero-playback gap between the two shortest exposure intervals was 29.10 percentage points.
-- After standardizing recommendation surface composition, the gap declined to 1.72 percentage points, representing a reduction of approximately 94.10%.
-- This suggests that differences in recommendation surface composition account for much of the observed zero-playback disparity under the selected reference distribution.


-- 3.7 Exposure Frequency Composition Across Exposure Intervals

-- Are shorter exposure intervals disproportionately associated with higher daily creator exposure frequencies?

-- Exposure frequency representation within each interval is compared with its overall distribution across repeated created interactions. 

WITH interval_frequency_distribution AS (
    SELECT
        exposure_interval_group,

        CASE exposure_interval_group
            WHEN 'Under_5_minutes' THEN 1
            WHEN '5-30_minutes'    THEN 2
            WHEN '30mins_2_hours'  THEN 3
            WHEN '2-6hours'        THEN 4
            WHEN '6-12hours'       THEN 5
            WHEN '12+ hours'       THEN 6
        END AS interval_order,

        daily_creator_exposure_group,

        MIN(daily_creator_exposure_number) AS
            exposure_order,

        -- Sample size
        COUNT(*) AS
            total_interactions,

        COUNT(DISTINCT (
            user_id, author_id, interaction_date, time_ms
        )) AS distinct_exposure_occasions,

        COUNT(DISTINCT user_id) AS
            distinct_users,

        COUNT(DISTINCT author_id) AS
            distinct_creators,

        -- Total interactions within each interval
        SUM(COUNT(*)) OVER interval_window AS
            total_interval_interactions,

        -- Exposure frequency share within each interval
        COUNT(*) * 100.0 /
        NULLIF(
            SUM(COUNT(*)) OVER interval_window, 0
        ) AS exposure_group_share_pct,

        -- Overall exposure frequency share
        SUM(COUNT(*)) OVER (
            PARTITION BY daily_creator_exposure_group
        ) * 100.0 /
        NULLIF(
            SUM(COUNT(*)) OVER (), 0
        ) AS overall_exposure_group_share_pct

    FROM
        interactions_with_engagement_features

    WHERE
        daily_creator_exposure_number > 1

    GROUP BY
        exposure_interval_group,
        daily_creator_exposure_group

    WINDOW interval_window AS (
        PARTITION BY exposure_interval_group
    )
)

SELECT
    exposure_interval_group,
    interval_order,
    daily_creator_exposure_group,
    exposure_order,
    total_interactions,
    distinct_exposure_occasions,
    distinct_users,
    distinct_creators,
    total_interval_interactions,

    ROUND(
        exposure_group_share_pct, 4
    ) AS exposure_group_share_pct,

    ROUND(
        overall_exposure_group_share_pct, 4
    ) AS overall_exposure_group_share_pct,

    ROUND(
        exposure_group_share_pct -
        overall_exposure_group_share_pct, 4
    ) AS exposure_group_share_gap_pp

FROM
    interval_frequency_distribution

ORDER BY
    interval_order,
    exposure_order;

-- Higher-frequency creator exposures were disproportionately represented within shorter exposure intervals.
-- Sixth and subsequent exposure accounted for 8.88% of interactions within five minutes, compared with 0.20% within 12+ hour interval.
-- The daily exposure reset may partially contribute to this relationship and should be considered during combined frequency and interval analysis.


-- 3.8 Consolidated Findings and Interpretation
----------------------------------------------------------------------------------------------------------------------------------------------------------------

-- 3.8.1 Distribution of Creator Exposure Intervals
-- -------------------------------------------------------------------------------------------------------------------------------------------------------------

-- The analysis examined 990,643 repeated interaction records representing 990,144 distinct creator exposure occasions.
-- Approximately 49.73% of repeated interactions occurred between 30 minutes and 6 hours after the preceding exposure.
-- The 2-6 hour interval accounted for the largest proportion of repeated interactions (26.60%), while exposures occurring within five minutes accounted for 3.95%.


-- 3.8.2 Primary Engagement Patterns
-- -------------------------------------------------------------------------------------------------------------------------------------------------------------

-- Click rates, long-view rates and average capped watch time increased consistently across successive exposure intervals.

-- Compared with exposures occurring within five minutes,the 12+ hour interval exhibited:

-- A 36.65% increase in click rate.
-- An 82.19% increase in long-view rate.
-- A 97.59% increase in average capped watch time.
-- Median capped watch time increased from 0.00% within five minutes to 9.11% within the 12+ hour interval.

-- These findings indicate a positive aggregate association between exposure spacing and content consumption.


-- 3.8.3 Secondary Engagement and Playback Behavior
-- -------------------------------------------------------------------------------------------------------------------------------------------------------------

-- Like, comment and profile entry rates generally increased with longer exposure intervals.

-- Within the 12+ hour interval, relative to exposures occurring within five minutes:
-- Like rate increased by 50.42%.
-- Comment rate increased by 49.93%.
-- Profile entry rate increased by 68.43%.
-- Excess playback rate increased by 113.27%.

-- Follow rates remained below the shortest-interval baseline across all subsequent exposure intervals.

-- Negative feedback exhibited a nonlinear relationship, peaking within the 30-minute-to-2-hour interval at 0.3282%,
-- representing a 66.75% increase relative to baseline.


-- 3.8.4 Recommendation Surface Composition
-- -------------------------------------------------------------------------------------------------------------------------------------------------------------

-- Recommendation surface composition varied considerably across exposure intervals.
-- Tab 0 accounted for 47.96% of interactions occurring within five minutes, compared with its overall share of 26.70% across repeated interactions.
-- Within the 30-minute-to-2-hour interval, Tab 0 accounted for 27.05% of interactions but 94.95% of negative feedback.
-- The negative feedback rate within Tab 0 itself peaked at 1.1519% during the same interval.
-- These findings suggest that the aggregate negative feedback peak was largely concentrated within Tab 0 and could not be explained by changes in its interaction share alone.


-- 3.8.5 Within-Surface Engagement Patterns
--------------------------------------------------------------------------------------------------------------------------------------------------------------------

-- Average capped watch time increased consistently across successive exposure intervals within Tabs 1 and 4.
-- Within Tab 1, average capped watch time increased from 27.57% to 40.51% between the shortest and longest intervals.
-- Within Tab 4, the corresponding increase was from 30.00% to 45.82%.
-- Tab 0 exhibited consistently high zero-playback rates, ranging from approximately 87.82% to 90.47%.
-- The relationship between exposure spacing and engagement therefore varied across recommendation surfaces.


-- 3.8.6 Surface-Standardized Zero Playback Analysis
---------------------------------------------------------------------------------------------------------------------------------------------------------------

-- The observed zero-playback rate declined from 56.03% within five minutes to 26.93% within the 5-30 minute interval, representing a gap of 29.10 percentage points.
-- Direct standardization was applied using the eligible interaction distribution of the 5-30 minute interval as the reference population.
-- Following standardization, the estimated zero-playback rate for exposures within five minutes declined to 28.65%.
-- The difference between the two intervals decreased from 29.10 to 1.72 percentage points, representing a 94.10% reduction in the observed gap.
-- Under the selected reference distribution, differences in recommendation surface composition accounted for much of the observed zero-playback disparity.

-- 3.8.7 Exposure Frequency Composition
-- ----------------------------------------------------------------------------------------------------------------------------------------------------------

-- Higher-frequency creator exposures were disproportionately represented within shorter exposure intervals.
-- Sixth and subsequent daily creator exposures accounted for 8.88% of interactions within five minutes, compared with 0.20% within the 12+ hour interval.
-- Conversely, second exposures accounted for 90.10% of interactions within the 12+ hour interval.
-- The observed association between exposure spacing and engagement may therefore partially reflect differences in exposure frequency composition.

-- 3.8.8 Analytical Limitations
-- ---------------------------------------------------------------------------------------------------------------------------------------------------------

-- Daily exposure boundaries:
-- Exposure intervals were calculated within the same calendar day. 
-- Cross-day creator exposures were excluded, and longer intervals were structurally less compatible with high daily exposure frequencies.

-- Recommendation context:
-- Numerical tab identifiers do not establish specific interface functionality or underlying user intent.

-- Playback interpretation:
-- Zero playback cannot be assumed to represent deliberate content rejection, and excess playback does not necessarily indicate intentional rewatching.

-- Standardization:
-- Direct standardization adjusted for recommendation surface composition using the selected reference distribution.
-- Other differences in user, creator and content characteristics remain unaccounted for.

-- Sample size:
-- Certain combinations of long exposure intervals and high exposure frequencies contained very few observations,limiting the reliability of detailed comparisons.

-- Causal interpretation:
-- The observed relationships are descriptive and do not establish that increasing exposure spacing directly improves engagement or prevents recommendation fatigue.


-- 3.8.9 Implications for Subsequent Analysis
--  ---------------------------------------------------------------------------------------------------------------------------------------------------------

-- Longer exposure intervals were generally associated with stronger consumption engagement, including within major recommendation surfaces.
-- However, recommendation surface composition and exposure frequency both varied across exposure intervals.
-- Subsequent analysis will examine the combined relationship  between creator exposure frequency, exposure spacing and user engagement.
-- Particular attention will be given to whether longer exposure intervals are associated with weaker engagement deterioration at comparable exposure frequencies.
-- These findings will inform hypotheses for potential creator exposure limits and recommendation cooldown strategies that could be evaluated experimentally.