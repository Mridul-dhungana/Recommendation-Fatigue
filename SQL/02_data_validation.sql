-- ========================================
-- VIDEO METADATA VALIDATION
-- ======================================

SELECT * 
FROM videos 
LIMIT 10;

SELECT COUNT(*) AS total_rows
FROM videos;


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

--2. Investigating the missing values across the video meta data
WITH missing_values AS(
		SELECT COUNT(*) AS Total_records, 
		COUNT (*) FILTER (where author_id IS NULL) AS Missing_author_IDs,
		COUNT(*) FILTER (where video_duration IS NULL) AS Missing_video_durations,
		COUNT(*) FILTER (where tag IS NULL) AS Missing_tags,
		COUNT (*) FILTER (where video_type is NULL) AS Missing_video_types,
		COUNT (*) FILTER (where upload_dt is NUll) AS Missing_upload_dates	
		FROM videos
		)
SELECT 
	Total_records,
	ROUND(
	Missing_author_IDs *100.0 / Total_records,2
	)AS missing_author_percentage,
	ROUND (
	Missing_video_durations * 100.0/ Total_records, 2
	) AS missing_video_durations_percentage,
	ROUND(
	Missing_tags * 100.0 / Total_records, 2
	)AS missing_tags_percentage,
	ROUND(
	Missing_Video_types * 100.0 / Total_records, 2
	)AS missing_videotypes_percentage,
	ROUND(
	Missing_upload_dates * 100.0 / Total_records, 2
	)AS missing_uploaddates_percentage
FROM missing_values;

-- When we first looked at the first ten entries in the table, we saw that video duration was null in the upload type LongPicture. 
--Is it the same for the entire LongPicture upload type?

--3. Calculating the missing video duration for each upload type 
WITH missing_analysis AS(
		SELECT 
			upload_type,
			COUNT(*) AS total_records,
			COUNT (*) FILTER (
				where video_duration IS NULL
			)AS missing_video_durations
		FROM videos
		GROUP BY upload_type
)

SELECT 
	upload_type,
	total_records,
	missing_video_durations,
	ROUND(
	missing_video_durations * 100.0/ total_records, 2
	)AS percentage_missing,
	ROUND(
	missing_video_durations * 100.0 /SUM (missing_video_durations) OVER(),2
	)AS contribution_to_total_missing_pct
FROM missing_analysis
ORDER BY missing_video_durations DESC;

-- Findings:
-- 573,057 records (13.11%) have missing video durations.
-- Missing durations occur in 9 of 32 upload types.
-- LongPicture, PictureCopy and PictureSet collectively
-- account for 94.61% of all missing durations.
-- PictureSet and StoryMoodTemplate have entirely
-- missing duration values.
-- LongPicture has only one non-NULL duration.

-- Interpretation:
-- Missingness appears strongly associated with upload format.
-- Picture-based content may lack a meaningful video duration.

-- Decision:
-- Preserve raw records and apply metric-specific filtering
-- during subsequent analysis.

-- 4. We also saw that around 3.14% tags were missing 
-- Are missing content tags concentrated within a particular video type?
WITH missing_tag_analysis AS(
	Select 
			video_type,
			Count (*) AS total_records,
			COUNT (*) Filter(Where tag IS NULL) As missing_tags
	FROM 
		videos
	GROUP BY 
		video_type
)

SELECT 
	video_type,
	total_records,
	missing_tags,
	ROUND (
	missing_tags * 100.0/ total_records, 2
	) AS missing_tags_pct,
	ROUND (
	missing_tags * 100.0 / sum (missing_tags) OVER(),2
	) AS contribution_to_missing_tags_pct
FROM 
	missing_tag_analysis
ORDER BY
	missing_tags DESC;

-- Findings: 
-- 137,484 records (3.14%) have missing content tags. 
-- NORMAL videos account for 99.97% missing tag records.
-- UNKNOWN has the highest missing rate (4.90%), although it only contains 245 records.
-- Advertisements have the lowest missing rate (0.31%).

-- Decision:
--Preserving records with missing tags; can be useful for analysis not requiring content categories
-- Evaluating potential selection bias before excluding records from content diveristy analysis. 

--5. Investigating overlapping missing values
-- Video duration and content tags were previously examined independently.
-- Among videos missing duration, what percentage are also missing content tags?
WITH tags_duration_relationship AS(
	SELECT 
		COUNT(*) AS total_records,
		COUNT (*) FILTER (
			WHERE video_duration IS NULL 
			AND tag IS NULL
			) AS missing_both,
		COUNT (*) FILTER (
			WHERE video_duration IS NULL 
			AND tag IS NOT NULL
			) AS missing_duration_only,
		COUNT (*) FILTER(
			WHERE tag IS NULL 
			AND video_duration IS NOT NULL
			) AS missing_tag_only,
		COUNT (*) FILTER(
			WHERE tag IS NOT NULL 
			AND video_duration IS NOT NULL
		) AS neither_missing
	FROM videos
	)

SELECT 
	ROUND(
		missing_both * 100.0 / total_records, 2
		) AS missing_both_pct,
	ROUND(
		missing_duration_only * 100.0 / total_records, 2
	) AS missing_duration_only_pct,
	ROUND(
		missing_tag_only * 100.0 / total_records, 2
	) AS missing_tag_only_pct,
	ROUND (
		neither_missing * 100.0 / total_records, 2
	) AS neither_missing_pct,
	ROUND (
		missing_both * 100.0 / 
		NULLIF(missing_both+ missing_duration_only,0), 2
	) AS missing_tag_given_missing_duration_pct
FROM 
	tags_duration_relationship;

-- Findings: 
-- 83.84% of records contain both duration and tag information. 
-- 16.16% are missing at least one of these fields. 
-- Only 0.09% of all records are missing both fields.
-- Among videos missing duration, only 0.69% also lacks content tags.

-- Analytical decision:
-- Retain records with missing duration for content diversity analysis when valid tags are also available. 
-- Apply metric-specific filtering during subsequent analysis. 

-- ==============================================================
-- INTERACTION TABLE VALIDATION
-- ==============================================================

--6. Validating the first Interaction file 
SELECT * 
FROM interactions
LIMIT 5;


SELECT 
	COUNT (*) AS total_interactions, 
	COUNT(DISTINCT user_id) AS unique_users,
	COUNT (DISTINCT video_id) AS unique_videos,
	MIN(interaction_date) AS earliest_date, 
	MAX(interaction_date) AS latest_date,
	COUNT(DISTINCT interaction_date) AS active_days
FROM interactions;

-- Findings:
-- Successfully imported 11,713,045 interaction records across 1000 usera and 4,369,953 unique videos.
-- The observation period spans 31 consecutive calendar from Aril 8 to May 8, 2022. 
-- Aggregate counts match the published dataset statistics.

--7. Validating the referential integrity between interactions and video metadata
-- How many interaction records have no matching video metadata?

SELECT 	
	COUNT (*) AS unmatched_interactions 
FROM 
	interactions AS i 
LEFT JOIN
	videos AS v
ON 	
	i.video_id=v.video_id
WHERE
	v.video_id IS NULL;

-- Findings
-- All 11,713,045 interaction records have matching video metadata.
-- No orphan interaction records were identified. 
-- Referential integrity is statisfied in the current data. 

-- How many videos in the videos table have no corresponding standard interaction records?

WITH videos_interaction_integrity AS(
	SELECT 
		COUNT (*) as unmatched_videos
	FROM 
		videos AS v
	LEFT JOIN 
		interactions AS  i
	ON
		v.video_id= i.video_id
	WHERE 
		i.video_id IS NULL
)
SELECT 
	unmatched_videos,
	ROUND(
		unmatched_videos * 100.0/ (SELECT COUNT (*) FROM VIDEOS), 4
	)AS unmatched_videos_pct
FROM 
	videos_interaction_integrity;

	
-- Findings: 
-- 1915 videos (0.04% of the video catalog) have no corresponding standard interaction records.
-- All interaction records have matching video metadata. 
-- An INNER JOIN on video_id will preserve all 11,713,045 standard interaction records. 

--8. Investigating duplicate interactions 

-- Can the combination of user_id, video_id, and time_ms uniquely identify each interaction?

SELECT 
	user_id,
	video_id,
	time_ms,
	COUNT(*) AS occurence_count
FROM 
	interactions
GROUP BY
	user_id,video_id,time_ms
HAVING 
	count(*) > 1
ORDER BY
	occurence_count DESC
LIMIT 20;

-- Here the same users have multiple different videos recorded at the exact same millisecond, each appearing multiple time

-- Quantifying additional occurences of user_id, video_id, and time_ms combinations

SELECT 
	COUNT(*) as total_records,
	COUNT(DISTINCT(user_id,video_id, time_ms))
	AS unique_combinations, 
	COUNT(*) - COUNT(DISTINCT(user_id,video_id,time_ms))
	AS additional_occurences
FROM 
	interactions;
	
-- 9. Investigating repeated interaction records
-- Focusing specifically on user_id 855 first. 
-- Are these exact duplicates or different engagment events?

SELECT *
FROM 	
	interactions
WHERE 
	user_id= 855
AND	
	video_id=2940827
AND
	time_ms=1649504864955;

-- Findings: 
-- The combination of user_id, video_id, and time_ms does not uniquely identify interaction records. 
-- 101,220 additional occurences were identified. 
-- A maximum occurence count of five was observed.
-- Manual inspection of one repeated combination revealed identical values across all 19 columns. 
-- Further investigation is required to quantify exact duplicates. 

-- 10. Quantifying exact duplicates

WITH unique_interactions AS (
	SELECT 
		DISTINCT *
	FROM
		interactions
),
interaction_counts AS(
	SELECT 
		(SELECT COUNT(*) FROM interactions) AS total_records, 
		COUNT(*) AS unique_records,
		COUNT(DISTINCT (user_id, video_id, time_ms))
            AS unique_combinations
		
	FROM unique_interactions
)

SELECT 
	total_records,
	unique_records,
	(total_records - unique_records) AS duplicate_count, 
	ROUND(
	(total_records - unique_records) * 100.0/ total_records,2
	) As duplicate_percentage,
	(unique_records-unique_combinations)
	AS additional_distinct_records
FROM 
	interaction_counts;

-- Findings: 
-- 94,224 exact duplicate rows were identified  across 19 columns, representing 0.80% of total records
-- 11,618,821 distinct interaction records remain
-- After exact deduplication, 6,996 additional occurences still share the same user_id , video_id and time_ms but 
-- differ in other recorded attributes

--Decision: 
-- Preserve the original interaction table.
-- Investigate differences in the remaining repeated combinations before establishing a cleaning strategy.


-- 11. What attributes differ when records share the same user ID, video ID, and timestamp
WITH unique_interactions AS(
	SELECT 
		DISTINCT *
	FROM
		interactions
),
repeated_interactions AS(
	SELECT 
		*,
		COUNT (*)
			OVER(
				PARTITION BY
					user_id, 
					video_id,
					time_ms		
				)As occurence_count
		FROM 
			unique_interactions
)

SELECT *
FROM 	
	repeated_interactions
WHERE
	occurence_count > 1
ORDER BY 
	user_id, video_id, time_ms DESC
LIMIT 
	20;

-- Findings: 

-- After removing exact duplicates, 6996 combinations of user_id, video_id, and time_ms occur exactly twice.
-- Manual inspection of 10 repeated pairs revealed that hourmin differed by 100 in each pair, while all other 18 attributes appeared identical 

-- Interpretation

-- This pattern suggest a potential inconsistency in how hourly interaction information was recorded. 

--12. Determining whether hourmin explains the remaining repeated interaction records.

WITH interactions_without_hourmin AS(
	SELECT 
		DISTINCT
			user_id,
			video_id, 
			interaction_date,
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
		interactions
),
basic_counts AS(
		SELECT
			COUNT (*) AS unique_records, 
			COUNT (DISTINCT (user_id, video_id, time_ms)) 
					AS unique_combinations,
			(SELECT COUNT(*) 
					FROM interactions_without_hourmin
					) AS unique_records_without_hourmin
		FROM (
			SELECT DISTINCT *
			FROM interactions
		) As unique_interactions
			
	)

SELECT 
	unique_records_without_hourmin,

	(unique_records - unique_records_without_hourmin)
	AS records_differing_only_in_hourmin, 

	ROUND(
		(unique_records- unique_records_without_hourmin) * 100.0/
			NULLIF(unique_records- unique_combinations, 0 ), 2
	)AS percentage_differing_only_in_hourmin,

	(unique_records_without_hourmin - unique_combinations) 
	AS remaining_combinations
FROM
	basic_counts;
	

-- Findings: 
-- Excluding hourmin reduced the distinct record count from 11,618,821 to 11,612,501.
-- 6320 (90.34%) of the 6,996 repeated combinations differ exclusively in hourmin. 
-- The 676 remaining combinations differ in atleast one attribute. 


-- 13. Do differences in interaction_date and hourmin explain the remanining 676 repeated combinations?

WITH interactions_without_hourmin_interactiondate AS(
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
		interactions
),
basic_calculation AS(
	SELECT 
		COUNT (*) AS unique_records_without_hourmin_date,
	(SELECT 
		COUNT( DISTINCT (user_id,video_id,time_ms) )
	FROM 
		interactions
	)AS unique_combinations
	
	FROM 
		interactions_without_hourmin_interactiondate
)

SELECT 
	unique_combinations, 
	unique_records_without_hourmin_date,
	(unique_records_without_hourmin_date - unique_combinations
	)AS remaining_combinations
FROM 
	basic_calculation;

-- Findings

-- Excluding interaction_date in addition to hourmin resolved 522 of the remaining 676 pairs. 
-- 154 repeated combinations remain, indicating differences in other recorded attributes. 

--14. Investigating the remaining 154 combinations.

WITH interactions_without_hourmin_interactiondate AS(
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
		interactions
),
repeated_interactions AS(
	SELECT *,
	COUNT(*) OVER(
	PARTITION BY 
		user_id,
		video_id,
		time_ms
	)AS occurence_count
	FROM 
		interactions_without_hourmin_interactiondate
)

SELECT *
FROM 
	repeated_interactions 
WHERE 
	occurence_count > 1
ORDER BY
	user_id, video_id, time_ms;

-- Findings: 

-- 154 repeated combinations remain across 308 records after excluding hourmin and interaction date. 
-- Manual inspection revealed differences in engagement attributes, including play_time_ms, long_view, and comment_stay_time. 

-- Analytical decision: 
-- Quantify differences across engagement attributes before establishing a deduplication strategy. 


--15. Quantifying differences in egagement attributes

-- Among the 154 repeated combinations, how many have different playtimes, long-view indicators and comment stay times?
WITH interactions_without_hourmin_interactiondate AS(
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
		interactions
),
engagement_differences AS(
	SELECT 
		COUNT(DISTINCT play_time_ms)
			AS different_play_times, 
		COUNT(DISTINCT long_view)
			AS different_long_views, 
		COUNT(DISTINCT comment_stay_time)
			AS different_comment_stay_times
	FROM
		interactions_without_hourmin_interactiondate
	GROUP BY
		user_id, 
		video_id, 
		time_ms
	HAVING 
		COUNT (*) > 1
),
combination_calculation AS(
	SELECT
	COUNT (*) AS total_combinations,
	COUNT (*) FILTER(	
		where different_play_times > 1
		) AS combinations_with_different_play_times, 
	COUNT(*) FILTER(
		where different_long_views > 1
		) AS combinations_with_different_long_views, 
	COUNT (*) FILTER (
		where different_comment_stay_times > 1
		)AS combinations_with_different_comment_stay_times,
	COUNT (*) FILTER(
				WHERE
					different_play_times > 1 or
					different_long_views > 1 or 
					different_comment_stay_times > 1
	)AS combinations_with_any_engagement_difference
	FROM 
	engagement_differences
)
SELECT
	total_combinations,
	combinations_with_different_play_times,
	ROUND(
	combinations_with_different_play_times * 100.0 / NULLIF (total_combinations,0), 2
	) AS play_time_combination_pct,
	combinations_with_different_long_views, 
	ROUND(
	combinations_with_different_long_views * 100.0 / NULLIF (total_combinations,0), 2
	) AS long_views_combination_pct, 
	combinations_with_different_comment_stay_times,
	ROUND(
	combinations_with_different_comment_stay_times * 100.0 / NULLIF (total_combinations,0), 2
	) AS different_comment_stay_times_combinations_pct,
	combinations_with_any_engagement_difference, 
	ROUND(
	combinations_with_any_engagement_difference * 100.0 / NULLIF (total_combinations, 0), 2
	) AS combinations_with_any_engagement_difference_pct
FROM
	combination_calculation;

-- Findings

-- Among the 154 remaining repeated combinations, 
-- 121 (78.57%) differ in play_time_ms,
-- 33 (21.43%) differ in long view,
-- 25 (16.23%) differ in comment_stay_time.

-- Differences across engagement attributes overlap, with some combinations exhibiting discrepancies in multiple engagement metrics.
-- 143 out of 154 repeated combinations (92.86%) exhibit differences in at least one of the three engagement attributes investigated. 
-- The remaining 11 combinations require further investigation into other attributes and potential missing values

-- Interpretation
-- Play time is the most frequently differing attribute among the three metrics investigated. 


--16. Investigating the final 11 combinations 

WITH interactions_without_hourmin_interactiondate AS(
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
		interactions
),
engagement_differences AS(
	SELECT
		user_id,
		video_id,
		time_ms,
		COUNT(DISTINCT play_time_ms)
			AS different_play_times, 
		COUNT(DISTINCT long_view)
			AS different_long_views, 
		COUNT(DISTINCT comment_stay_time)
			AS different_comment_stay_times
	FROM
		interactions_without_hourmin_interactiondate
	GROUP BY
		user_id, 
		video_id, 
		time_ms
	HAVING 
		COUNT (*) > 1
)

SELECT 
	user_id,
	video_id,
	time_ms
FROM
	engagement_differences
WHERE
	different_play_times <=1
AND
	different_long_views <=1
AND
	different_comment_stay_times <=1;


-- Findings: 

-- 11 repeated combinations remain for which no differences were detected in the three engagement attributes investigated using COUNT (DISTINCT).
-- Further inspection is required to identify the attributes distinguishing these records. 

-- 17. Investigating the attributes that distinguish the remaining 11 repeated interaction combinations

WITH interactions_without_hourmin_interactiondate AS(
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
		interactions
),
engagement_differences AS(
	SELECT
		user_id,
		video_id,
		time_ms,
		COUNT(DISTINCT play_time_ms)
			AS different_play_times, 
		COUNT(DISTINCT long_view)
			AS different_long_views, 
		COUNT(DISTINCT comment_stay_time)
			AS different_comment_stay_times
	FROM
		interactions_without_hourmin_interactiondate
	GROUP BY
		user_id, 
		video_id, 
		time_ms
	HAVING 
		COUNT (*) > 1
),
unexplained_combinations AS (
	SELECT 
		user_id,
		video_id,
		time_ms
	FROM
		engagement_differences
	WHERE
		different_play_times <=1
	AND
		different_long_views <=1
	AND
		different_comment_stay_times <=1
)

SELECT 
	i.*
FROM 
	interactions_without_hourmin_interactiondate AS i 
INNER JOIN
	unexplained_combinations AS u
ON
	i.user_id=u.user_id
	AND
	i.video_id=u.video_id
	AND
	i.time_ms=u.time_ms
ORDER BY
	user_id, 
	video_id,
	time_ms;

-- Findings

-- Manual inspection of the remaining repeated combinations revealed discrepancies in binary engagement indicators, including is_follow, 
-- is_profile_enter, is_click and is_forward. 
-- Play time and video duration remained identical within all 11 repeated combinations. 

-- Analytical decision
-- Preserve the original interaction table. 
-- Account for conflicting engagement attributes when developing the deduplication strategy.

-- 18. Investigating missing values across interaction attributes

-- Does the interactions table contain any value with at least one NULL value

SELECT 
	COUNT (*) AS total_records,
	COUNT (*) FILTER (
		WHERE NOT (ROW(i.*) IS NOT NULL)
	)AS records_with_missing_values
FROM interactions as i;

-- Findings:

-- All 11,713,045 interaction records contain non-Null values across all 19 attributes. 
-- No SQL NUll values were  identified. 

-- Analytical decision
-- No NULL-value imputation or exclusion is required for the interaction table. 

-- 19. Validating the binary engagement indicators.
-- Do all binary indicators contain 0 and 1?

SELECT 
	COUNT (*) FILTER(
		WHERE is_click NOT IN (0,1)
	)AS invalid_is_click,
	COUNT (*) FILTER(
		WHERE is_like NOT IN (0,1)
	)AS invalid_is_like, 
	COUNT(*) FILTER(
		WHERE is_follow NOT IN (0,1)
	) AS invalid_is_follow,
	COUNT(*) FILTER(
		WHERE is_comment NOT IN (0,1)
	)AS invalid_is_comment,
	COUNT (*) FILTER(
		WHERE is_forward NOT IN (0,1)
	)AS invalid_is_forward,
	COUNT(*) FILTER(
		WHERE is_hate NOT IN (0,1)
	)AS invalid_is_hate,
	COUNT(*) FILTER(
		WHERE long_view NOT IN (0,1)
	)AS invalid_long_view,
	COUNT(*) FILTER(
		WHERE is_profile_enter NOT IN (0,1)
	)AS invalid_is_profile_enter,
	COUNT(*) FILTER(
		WHERE is_rand NOT IN (0,1)
	)AS invalid_is_rand
FROM
	interactions;

-- Findings:

-- All nine binary indicators contain only valid binary values (0,1) across 11,713,045 records. 

-- Analytical Decision
--No binary value correction is required. 


--20. Validating watch time and video duration
-- Are there any unusual or potentially invalid play time and duration values?

WITH satisfied_watchtime_video_duration AS(
	SELECT 
		COUNT(*) AS total_records,
		COUNT (*) FILTER(
			WHERE play_time_ms < 0
			)AS negative_watch_time,
		COUNT (*) FILTER(
			WHERE play_time_ms =0
		)AS zero_recorded_play_time,
		COUNT(*) FILTER(
				WHERE duration_ms < 0
		) AS negative_video_duration,
		COUNT(*) FILTER(
			WHERE duration_ms = 0
		)AS zero_recorded_video_duration,
		COUNT(*) FILTER(
			WHERE play_time_ms > duration_ms
		)AS watch_time_exceeding_video_duration
	FROM
		interactions
)

SELECT
	total_records,
	negative_watch_time, 
	zero_recorded_play_time, 
	ROUND(
		zero_recorded_play_time * 100.0 / total_records, 2
	)AS zero_recorded_play_time_pct,
	negative_video_duration, 
	zero_recorded_video_duration,
	ROUND(
		zero_recorded_video_duration * 100.0 / total_records, 2
	)AS zero_recorded_video_duration_pct,
	watch_time_exceeding_video_duration,
	ROUND(
		watch_time_exceeding_video_duration * 100.0 / total_records, 2
	)AS watch_time_exceeding_video_duration_pct
FROM
	satisfied_watchtime_video_duration;


-- Findings: 

-- No negative watch times or video durations were identified. 
-- 2338276 interactions (19.96%) recorded zero play time.
-- 937643 interactions (8.01%) recorded zero video duration. 
-- 2440142 interactions (20.83%) recorded play time exceeding the recorded video duration

-- Interpretation: 

-- Zero play time may represent skipped or unclicked recommendations. 
-- Zero video duration may be associated with certain content formats. 
-- Play time exceeding video duration may indicate repeated playback, looping, or recording inconsistencies. 

-- Analytical Decisions:
-- Retain zero-play-time interactions for engagement analysis.
-- Exclude zero-duration records from watch percentage calculations.
-- Investigate interactions where play time exceeds video duration before establishing outlier treatment.

-- Further investigation
-- Among interactions with zero video duration, how many recorded positive play time?

-- 21. Investigating the relationship between recorded play time and video duration

WITH video_duration_play_time AS(
	SELECT 
		COUNT(*)
			AS total_records, 
		COUNT(*) FILTER(
			WHERE
				duration_ms=0
		)AS zero_video_duration,
		COUNT(*) FILTER(
			WHERE 
				duration_ms > 0
		)AS positive_video_duration,
		COUNT(*) FILTER(
			WHERE 
				duration_ms=0 
			AND
				play_time_ms=0
		)AS zero_duration_and_zero_play_time,
		COUNT(*) FILTER(
			WHERE 
				duration_ms=0 
			AND 
				play_time_ms > 0
		)AS zero_duration_positive_play_time,
		COUNT(*) FILTER(
			WHERE 
				duration_ms > 0
			AND 
				play_time_ms = 0
		)AS positive_duration_and_zero_play_time, 
		COUNT(*) FILTER (
			WHERE 
				play_time_ms > duration_ms
		) AS play_time_exceeds_duration,
		COUNT(*) FILTER(
			WHERE 
				duration_ms > 0
			AND 
				play_time_ms > duration_ms
		)AS positive_duration_with_play_time_exceeding_duration
	FROM
		interactions
)

SELECT
	total_records,
	zero_video_duration, 
	positive_video_duration, 
	zero_duration_and_zero_play_time, 
	zero_duration_positive_play_time, 
	positive_duration_and_zero_play_time, 
	positive_duration_with_play_time_exceeding_duration, 
	ROUND(
		zero_duration_positive_play_time * 100.0 / NULLIF (zero_video_duration,0), 2
	)AS positive_play_given_zero_duration_pct,
	ROUND(
		positive_duration_with_play_time_exceeding_duration * 100.0 / NULLIF(positive_video_duration,0),2
	)AS excess_play_given_positive_duration_pct,
	ROUND(
		zero_duration_positive_play_time * 100.0/ NULLIF (play_time_exceeds_duration, 0),2
	)AS excess_play_given_zero_video_duration_pct
FROM
	video_duration_play_time;

--Findings: 

--671012  (71.56%)  of the 937,643 interactions with zero video duration recorded positive play time. 
-- Among interactions with positive video duration, 1769130 (16.42%) recorded playtime exceeding the recorded video duration. 
-- Zero duration interactions account for 27.50% of all records where play time exceeds duration. 

-- Analytical decisions
-- Retain zero-duration interactions for engagement metrics that do not require video duration 
-- Restrict watch percentage calculations to interactions with positive video duration
-- Preserve records with watch percentages excceding 100% for potential replay and outlier analysis. 

--22. Investigating simultaneous video exposure

-- Are multiple distinct videos recorded for the same user at the exact same millisecond?

WITH simultaneous_video_exposure AS(	
	SELECT
		user_id,
		time_ms,
		COUNT (
			DISTINCT video_id
		)AS distinct_video_count
	FROM
		interactions
	GROUP BY 
		user_id ,
		time_ms
)

SELECT 
	user_id,
	time_ms,
	distinct_video_count
FROM
	simultaneous_video_exposure
WHERE 
	distinct_video_count > 1
ORDER BY 
	distinct_video_count DESC
LIMIT 20;

--Findings
-- A maximum of 20 distinct videos were recorded for a single user at the same millisecond. 

--Interpretation
-- Multiple videos sharing identical timestamps may indicate batch recommendation logging.
--Exact chronological ordering cannot be established for videos sharing the same time stamp. 

-- 22.1 How frequently are multiple distinct videos recorded for the same user at the same time stamp?

WITH simultaneous_video_exposure AS(	
	SELECT
		user_id,
		time_ms,
		COUNT (
			DISTINCT video_id
		)AS distinct_video_count
	FROM
		interactions
	GROUP BY 
		user_id ,
		time_ms
),
calculation AS(
	SELECT
		COUNT (*) 
			AS total_user_timestamp_combination, 
		COUNT(*) FILTER (
			WHERE distinct_video_count =1
		)AS combinations_containing_one_distinct_video,
		COUNT (*) FILTER (
			WHERE distinct_video_count > 1
		)AS combinations_containing_multiple_distinct_videos,
		 MAX(distinct_video_count) 
		 	AS maximum_distinct_video_count,
		COUNT (DISTINCT user_id) FILTER (
			WHERE distinct_video_count > 1
		)AS number_of_users_affected

	FROM 	
		simultaneous_video_exposure	
)

SELECT 
	total_user_timestamp_combination, 
	combinations_containing_one_distinct_video,
	combinations_containing_multiple_distinct_videos, 
	ROUND(
		combinations_containing_multiple_distinct_videos * 100.0 / 
		NULLIF (total_user_timestamp_combination,0), 2
	)AS percentage_containing_multiple_videos,
	maximum_distinct_video_count, 
	number_of_users_affected
FROM
	calculation;

-- Findings: 

--2030705 distinct user-timestamp combinations were identified across the interaction dataset. 
--1872543 combinations (92.21%) contain multiple distinct videos  sharing the same time stamp.
-- A maximum of 20 distinct video were recorded for a single user at the same millisecond.
-- All 1000 users experienced shared timestamps at least once. 

-- Interpretation
--The widespread occurence of shared timestamps suggests a systematic recoring pattern. 
-- Exact exposure ordering within shared timestamps cannot be established using time_ms alone. 

--22.2 Investigating simultaneous creator exposure. 

-- How frequently are multiple distinct videos from the same creator recorded for the same user at the exact same timestamp?

WITH video_interaction AS(
	SELECT 
		i.user_id, 
		i.time_ms,
		i.video_id,
		v.author_id
	FROM
		videos AS v
	INNER JOIN
		interactions as i 
	ON 
		v.video_id= i.video_id
),
joint_calculation AS(
	SELECT
		user_id, 
		time_ms,
		author_id,
		COUNT (DISTINCT video_id)
			AS distinct_video_count
	FROM
		video_interaction
	GROUP BY 
		user_id,
		time_ms,
		author_id
)
	

SELECT 
	user_id,
	time_ms, 
	author_id,
	distinct_video_count
FROM 
	joint_calculation
WHERE 
	distinct_video_count > 1
ORDER BY
	distinct_video_count DESC
LIMIT 20;

-- Findings: 

-- A maximum of 11 distinct videos from the same creator were recorded for a single user at an identical timestamp. 
-- Multiple instances of same-creator videos sharing timestamps were observed. 

-- Interpretation: 
-- Timestamp ties introduce ambiguity when assigning sequential creator exposure numbers.

-- Further incestigation
-- Quantify the prevalence of shared timestamps involving multiple videos from the same creator. 

--22.3 Quantifying the prevalence


WITH video_interaction AS(
	SELECT 
		i.user_id, 
		i.time_ms,
		i.video_id,
		v.author_id
	FROM
		videos AS v
	INNER JOIN
		interactions as i 
	ON 
		v.video_id= i.video_id
),
joint_calculation AS(
	SELECT
		user_id, 
		time_ms,
		author_id,
		COUNT (DISTINCT video_id)
			AS distinct_video_count
	FROM
		video_interaction
	GROUP BY 
		user_id,
		time_ms,
		author_id
),
prevalence_calculation AS(
	SELECT
		COUNT (*)
			AS total_user_timestamp_creator_combinations, 
		COUNT(*) FILTER (
			WHERE 
				distinct_video_count > 1
		) AS combinations_containing_multiple_distinct_videos,
		MAX(distinct_video_count) 
			AS maximum_distinct_video_count,
		COUNT(DISTINCT user_id) FILTER(
			WHERE  distinct_video_count > 1
		) AS distinct_users_affected,
		COUNT(DISTINCT author_id) FILTER (
			WHERE distinct_video_count > 1
		)AS distinct_creators_affected
	FROM
		joint_calculation
)

SELECT
	total_user_timestamp_creator_combinations, 
	combinations_containing_multiple_distinct_videos,
	ROUND(
		combinations_containing_multiple_distinct_videos * 100.0 / 
		NULLIF(total_user_timestamp_creator_combinations, 0), 4
	) AS percentage_containing_multiple_distinct_videos,
	distinct_users_affected,
	distinct_creators_affected,
	maximum_distinct_video_count
FROM
	prevalence_calculation;

--	Findings: 
-- Among 11610877 distinct user-timestamp-creator combinations, only 573(0.0049%) contain multiple distinct videos from the same creator. 
-- These combinations involve 101 distinct users and 395 distinct creators. 
-- A maximum of 11 distinct videos from the same creator were recorded at an identical timestamp. 

--Interpretation
-- Although shared timestamps are common across videos, simultaneous same-creator records are relatively rare. 

-- Analytical decision
-- Treat same-creator videos recorded at an identical timestamp as a single exposure occasion when assigning sequential creator exposure numbers. 

-- Step 23. Establishing the data cleaning and deduplication strategy

-- Validating recorded interaction dates against dates derived from Unix timestamps.

SELECT
	user_id,
	video_id, 
	interaction_date,
	time_ms, 
	TO_TIMESTAMP(time_ms/1000.0)
		AT TIME ZONE 'Asia/Shanghai' AS derived_timestamp,
-- Time zone is Asia/ Shanghai as this dataset originates from a Chinese platform. 
-- time_ms was in millisecond, converting it into second
	
	(TO_TIMESTAMP(time_ms/1000.0)
		AT TIME ZONE 'Asia/Shanghai'):: DATE 
		AS derived_date
FROM 
	interactions
LIMIT 
	20;

--23.1 How frequently does the recorded interaction date differ from the date derived from the Unix timestamp?

WITH interaction_date_mismatch AS(
	SELECT
		interaction_date, 
		(TO_TIMESTAMP(time_ms/1000.0)
		AT TIME ZONE 'Asia/Shanghai'):: DATE 
		AS derived_date
FROM 
	interactions
),
calculation AS (
	SELECT
		COUNT(*)
			AS total_records,
		COUNT(*) FILTER(
			WHERE interaction_date=derived_date
		) AS matching_dates,
		COUNT(*) FILTER(
			WHERE interaction_date <> derived_date
		)AS mismatching_dates
	FROM
		interaction_date_mismatch
)

SELECT 
	total_records, 
	matching_dates, 
	mismatching_dates, 
	ROUND(
		mismatching_dates * 100.0 / 
			NULLIF (total_records,0), 2
	)AS mismatch_pct
FROM
	calculation;

-- Findings: 
-- 82817 interactions (0.71%) recorded an interaction date different from the date derived from the Unix timestamp using the Asia/ Shanghai time zone.

-- Further investigation is required to determine the magnitude and direction of these discepancies before selecting the date attribute for daily exposure analysis. 


-- 23.2 Investigating the magnitude and direction of date discrepancies


WITH interaction_date_mismatch AS(
	SELECT
		interaction_date, 
		(TO_TIMESTAMP(time_ms/1000.0)
		AT TIME ZONE 'Asia/Shanghai'):: DATE 
		AS derived_date
FROM 
	interactions
),
date_discrepencies AS(
	SELECT 
		interaction_date, 
		derived_date, 
		(interaction_date - derived_date)
		AS date_difference_days
	FROM
		interaction_date_mismatch
	WHERE 
		interaction_date <> derived_date 
)
SELECT 
	date_difference_days, 
	COUNT (*) 
		AS record_count 
FROM 
	date_discrepencies
GROUP BY 
	date_difference_days;

-- Findings: 
-- All 82817 data discrepencies occur in the same direction and have the same magnitude. 
-- The recorded interaction date is ecaxtly one calendar day ahead of timestamp-derived date in every case. 
-- Further investigation is required to determine whether these discrepencies are concentrated near midnight. 

-- 23.3 Investigating the hourly distribution of data discrepencies
-- Are these discrepencies concentrated during the final_hours of the day. 


WITH interaction_date_mismatch AS(
	SELECT
		interaction_date,
		time_ms,
		TO_TIMESTAMP(time_ms/1000.0)
		AT TIME ZONE 'Asia/Shanghai'
		AS derived_timestamp,
		(TO_TIMESTAMP(time_ms/1000.0)
		AT TIME ZONE 'Asia/Shanghai'):: DATE 
		AS derived_date
	
FROM 
	interactions
),
calculation AS (
	SELECT
		COUNT(*)
			AS total_records,
		COUNT(*) FILTER(
			WHERE interaction_date <> derived_date
		)AS mismatching_dates,
		EXTRACT (
			HOUR FROM 
				derived_timestamp
			)AS interaction_hour
	FROM
		interaction_date_mismatch
	GROUP BY
			interaction_hour
)
SELECT 
	interaction_hour, 
	total_records, 
	mismatching_dates, 
	ROUND (
		mismatching_dates * 100.0 / 
			NULLIF(total_records, 0 ),2
	)AS mistmatch_pct,
	ROUND(
		mismatching_dates * 100.0 /
			NULLIF (SUM (mismatching_dates) OVER(),0), 2
	)AS share_of_total_mismatches_pct
	
FROM 
	calculation
ORDER BY
	interaction_hour;

-- Findings
-- All 82,817 data discrepencies occured during the final three hours of the day (Asia/ Shanghai).
-- 82,216 discrepancies (99.27%) occured during the final hour of the day. 
-- Among the 531,273 interactions recorded during hour 23, 15.48% exhibited a date discrepancy. 
-- The concentration of discrepancies near midnight suggests a potential date rollover or logging delay. THe underlying cause remains unverified. 

-- Analytical decision
-- Use the timestamp-derived date (Asia/Shanghai) for daily creator exposure analysis to maintain consistency between chronological ordering and daily exposure grouping 

-- Preserve the original interaction_date for auditing and reproducibility. 



-- 23.4 Establishing the deduplication strategy for conflicting interaction records.

--Quantifying the prevalence of conflicting interaction records after removing exact duplicates and excluding redudndant date and hour attributes

WITH interactions_without_hourmin_interactiondate AS(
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
		interactions
),
engagement_differences AS(
	SELECT
		user_id,
		video_id,
		time_ms,
		COUNT(*) 
			AS total_records
	FROM
		interactions_without_hourmin_interactiondate
	GROUP BY
		user_id, 
		video_id, 
		time_ms
),
summary_aggregation AS(
	SELECT
		 COUNT(*) AS
			total_interaction_combinations,
		COUNT(*) FILTER(
			WHERE total_records =1
		)AS non_conflicting_combinations, 
		COUNT(*) FILTER(
			WHERE total_records > 1
		)AS conflicting_combinations,
		COUNT(DISTINCT user_id) AS total_users,
		COUNT(DISTINCT user_id) FILTER(
			WHERE total_records > 1
		)AS affected_users,
		COUNT(DISTINCT video_id) FILTER(
			WHERE total_records > 1
		)AS affected_videos
	FROM
		engagement_differences
)

SELECT 
	total_interaction_combinations, 
	non_conflicting_combinations, 
	conflicting_combinations, 
	ROUND(
		conflicting_combinations * 100.0 / 
			NULLIF(total_interaction_combinations, 0),4
	)AS conflicting_combinations_pct,
	affected_users, 
	ROUND(
		affected_users * 100.0 / 
		NULLIF(total_users, 0),2
	)AS affected_users_pct,
	affected_videos
FROM 
	summary_aggregation;

--Findings

-- Of the 11611825 distinct user-video-timestamp combinations,154 (0.0013%) contained conflicting interaction atrributes. 
-- These conflicts affected 125 distinct users (12.5% of all users) and 154 distinct videos. 
-- Although conflictswere rare at the interaction level, they were distributed across a meaningful proportion of the user population. 


-- ============================================================================================
-- Establishing Conflict resolution strategy
-- ============================================================================================

-- 1. Preserve the original interaction table for reproducibility and auditing.
-- 2. Remove exact duplicate records from the analytical dataset. 
-- 3. Derive interaction dates and hours from time_ms using Asia/ Shanghai time zone. 
-- 4. Flag the 154 conflicting interaction combinations. 
-- 5. Retain one record per unique user-video-timestamp combination to prevent inflated exposure count.
-- 6. Apply attribute-level conflict resolution by preserving consistent attribute values and assigning 
-- 		NULL only to attributes containing conflicting values. 
-- 7. Exclude unresolved attribute values from their respective engagement metric calculations.

-- =============================================================================================
-- Data validation summary
-- =============================================================================================

-- The validation process examined: 
-- 1. Table structure and data completeness. 
-- 2. Identifier uniqueness and referential integrity. 
-- 3. Duplicate and conflicting interaction records. 
-- 4. Missing values and binary indicator validity. 
-- 5. Watch time and video duration consistency. 
-- 6. Simultaneous video and creator exposure. 
-- 7. Timestamp and interaction date consistency. 

-- Data quality issues have been identified, quantified, and documented. 
-- The cleaning and deduplication stratefies established during validation will be implemented in the data cleaning stage.

