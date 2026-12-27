# Recommendation Fatigue

**Does engagement change when the same creator appears repeatedly in someone’s feed during a single day?**

The cleaned [KuaiRand-1K](https://kuairand.com/) dataset contains **11,202,839 interactions from 1,000 users over 30 days**, April 8 through May 7, 2022. The final PostgreSQL view, `interactions_with_engagement_features`, keeps one row per user, video and millisecond timestamp.

**Project status** · Data cleaning, feature engineering and validation are complete. Exploratory analysis is next. Whether engagement declines with repetition remains an open question.

## Why counting recommendations is tricky

On April 26 at 08:41:02.009 Shanghai time, the log recorded **11 videos from one creator** for a single user. Just 5.816 seconds later, it recorded eight videos from that creator. Seven appeared in both groups.

That gives three different counts for the same sequence.

| What we count | Result |
| --- | ---: |
| Video records across both timestamps | 19 |
| Distinct videos | 12 |
| Distinct times the creator appeared in the log | 2 |

The timestamps cannot establish which of the 11 videos came first. The [exposure sequence](SQL/04_feature_engineering.sql#L145-L157) assigns all 11 videos the same exposure number and the next eight videos the following number. Each video keeps its own engagement record.

Across the full logs, [timestamp checks](SQL/02_data_validation.sql#L1022-L1248) found multiple videos in 92.21% of user–timestamp groups. Once grouped by creator as well, just 573 of 11,610,877 groups (0.0049%) contained multiple distinct videos.

## From raw records to the analysis window

The [cleaning script](SQL/03_data_cleaning.sql) creates seven views and leaves both source tables unchanged. Only flagged pairs pass through `resolved_conflicts` before they rejoin the other rows.

| Stage | Rows | What changed |
| --- | ---: | --- |
| `interactions` | 11,713,045 | Combined the two standard recommendation logs. |
| `interactions_deduplicated` | 11,611,979 | Removed 101,066 redundant rows (0.86%) by comparing 17 fields. |
| `interactions_standardized` | 11,611,979 | Derived local timestamps, dates and hours from `time_ms`. |
| `interactions_flagged` | 11,611,979 | Flagged 308 records across 154 conflicting pairs. |
| `resolved_conflicts` | 154 | Consolidated only the flagged pairs, one row per pair. |
| `interactions_combined` | 11,611,825 | Reunited the 154 resolved rows with 11,611,671 unflagged rows. |
| `interactions_cleaned` | 11,611,825 | Restored local time fields and kept all 32 observed dates. |
| `interactions_analytical` | **11,202,839** | Selected the 30-day window, retaining all 1,000 users and 95.64% of raw rows. |

The [final check](SQL/03_data_cleaning.sql#L780-L823) found 11,202,839 distinct `(user_id, video_id, time_ms)` combinations, matching the row count. Of these, 11,202,687 had no conflict and 152 came from resolved pairs.

### Which engagement values can we trust?

The [duplicate checks](SQL/02_data_validation.sql#L263-L817) found 94,224 exact duplicate rows. Ignoring `hourmin` removed another 6,320 copies. Ignoring `interaction_date` as well removed 522 more. The cleaning script derives the date and hour from `time_ms`.

The remaining **154 pairs** involved 125 users. Play time differed in 121 pairs, the long-view flag in 33 and time spent in comments in 25. These counts overlap because a pair can disagree on several fields.

[Conflict resolution](SQL/03_data_cleaning.sql#L380-L654) kept each agreed value and set each disputed field to `NULL`. Across 14 fields per pair, this preserved **1,941 of 2,156 values (90.03%)**. The other 215 became `NULL`.

For example, if two records agree on a like but disagree on play time, the interaction still counts once toward exposure and contributes to the like rate. It drops out of the average play time. The `is_conflicting` flag identifies these resolved rows for later checks.

### Why April 8 through May 7?

The source dates span April 8 through May 8. When [compared with dates derived from `time_ms`](SQL/02_data_validation.sql#L1249-L1414) in `Asia/Shanghai`, 82,817 recorded dates were one day ahead. Of those discrepancies, 99.27% occurred in the hour before midnight. Assigning an interaction to the following day can make a repeat appearance look like that day’s first.

The [boundary checks](SQL/03_data_cleaning.sql#L214-L306) found 32 local dates. April 7 had only two active hours. May 8 had activity in all 24 hours, but the last record was at 23:52:09. The primary window conservatively excludes both dates. All 30 retained days have activity in every hour. The full `interactions_cleaned` view remains available to test how including May 8 affects the results.

## Other data quality checks

- **Catalog coverage.** [Every interaction matched a video](SQL/02_data_validation.sql#L1-L262). The catalog contains 4,371,868 unique videos from 1,407,475 creators, including 1,915 videos absent from the standard logs. Duration was missing for 573,057 videos (13.11%), with three picture formats accounting for 94.61% of those cases. Tags were missing for 137,484 videos (3.14%). Only 0.09% lacked both fields.
- **Engagement indicators.** The [raw interaction checks](SQL/02_data_validation.sql#L818-L1021) found no missing values in the 19 fields. All nine binary indicators contained only 0 or 1.
- **Watch time.** The raw logs contain 2,338,276 interactions with zero play time. Of 937,643 interactions with zero duration, 671,012 still recorded positive play time. Another 1,769,130 had play time above a positive duration. A watch-time ratio requires a positive duration. Zero play time alone cannot establish a deliberate skip, and excess play time alone cannot establish a replay.

## How the project measures repeated exposure

[Feature engineering](SQL/04_feature_engineering.sql) links each video to its creator and adds [11 features](SQL/04_feature_engineering.sql#L2176-L2242). For each user and creator, numbering starts at 1 each Shanghai calendar day and continues across app tabs.

**998 of 1,000 users** encountered a creator more than once on at least one day. Across [10,211,778 distinct combinations of user, creator and day](SQL/04_feature_engineering.sql#L201-L263), 718,894 (7.04%) included a repeat.

| What the view measures | How to interpret it |
| --- | --- |
| [Exposure number](SQL/04_feature_engineering.sql#L329-L382) | The position of an appearance in that day’s sequence. Positions 1–5 stay separate, followed by 6–10 and 11+. |
| [Time since the previous appearance](SQL/04_feature_engineering.sql#L429-L478) | The first appearance has a `NULL` gap. Across 990,144 repeat occasions, the [median gap was 133.10 minutes](SQL/04_feature_engineering.sql#L520-L576), compared with a mean of 242.67 minutes. |
| [Watch time relative to video length](SQL/04_feature_engineering.sql#L1126-L1164) | The view divides nonnegative play time by positive video duration. It retains the original ratio, a version capped at 100% and a flag for playback beyond the video length. |

The [30-day window](SQL/04_feature_engineering.sql#L1743-L1788) covers **1,373,536 creators** out of 1,407,475 in the full catalog. Its 11,202,839 video interactions represent **11,201,922 distinct exposure occasions**. The [917 extra video rows](SQL/04_feature_engineering.sql#L799-L837) share a user, creator and millisecond with another video. Each video still contributes its own engagement record.

### Which interactions count toward each rate?

- **Watch time.** Watch-time ratios were available for 10,301,847 interactions (91.96%). [Playback exceeded video length 1,705,120 times](SQL/04_feature_engineering.sql#L1043-L1097). That’s 16.55% of eligible interactions and 15.22% of all interactions. [Capping](SQL/04_feature_engineering.sql#L1226-L1331) reduced the mean from 42.22% to 32.09% and left the median at 11.24%. The 900,992 ineligible rows still count toward exposure history.
- **Engagement indicators.** Each rate uses the rows with a recorded value for that indicator. For example, the [forward rate](SQL/04_feature_engineering.sql#L918-L962) was 0.0787% (8,815 forwards across 11,202,838 known outcomes). One interaction had conflicting forward flags.
- **App tabs.** One interaction had [conflicting tab IDs](SQL/04_feature_engineering.sql#L1509-L1558) of 0 and 1. It stays in the overall counts. Comparisons between tabs use the 11,202,838 interactions with a known tab.

The [consistency checks](SQL/04_feature_engineering.sql#L2026-L2131) found no discrepancies in the exposure or watch-time calculations.

## Next analysis

The [mix of tabs](SQL/04_feature_engineering.sql#L1641-L1695) changes with exposure number. Tab 0 accounts for 20.19% of first-exposure interactions and 34.55% of interactions at position 11 or later. Its [overall long-view rate](SQL/04_feature_engineering.sql#L1560-L1640) is 3.97%, compared with 31.70% on Tab 1 and 42.84% on Tab 4. A shift in where interactions occur could therefore change the overall rate even if rates within each tab stayed constant.

The next analysis will compare engagement by exposure number and time gap, both overall and within Tabs 0, 1 and 4. It will keep exposure numbers fixed across tabs and test how results change when the tab mix stays constant. Only [250 users reached the 11+ group](SQL/04_feature_engineering.sql#L1384-L1431), so each comparison will report user coverage. These observational comparisons cannot establish that repeated recommendations caused fatigue.

## Reproduce the dataset

This project uses the two standard recommendation logs and the basic video catalog from [KuaiRand-1K](https://zenodo.org/records/10439422). The randomized log is outside the scope of this analysis.

| Source file | Rows | PostgreSQL table |
| --- | ---: | --- |
| `log_standard_4_08_to_4_21_1k.csv` | 5,055,984 | `interactions` |
| `log_standard_4_22_to_5_08_1k.csv` | 6,657,061 | `interactions` |
| `video_features_basic_1k.csv` | 4,371,868 | `videos` |

<details>
<summary>Set up PostgreSQL, import the CSVs and build the views</summary>

Use a running PostgreSQL server, `psql` and a role that can create a database. The project uses PostgreSQL 18.1. Allow several GB of disk space for the tables and temporary sorts.

1. Download [KuaiRand-1K.tar.gz](https://zenodo.org/records/10439422/files/KuaiRand-1K.tar.gz) and extract it. Copy the three CSVs above into `data/` at the repository root. Git ignores these local CSVs.
2. From the repository root, run the following in Bash or Zsh against a fresh database. The [table definitions](SQL/01_create_tables.sql) follow CSV column order, so the source field `date` loads into `interaction_date`.

```bash
createdb recommendation_fatigue
psql -X -v ON_ERROR_STOP=1 -d recommendation_fatigue -f SQL/01_create_tables.sql

psql -X -v ON_ERROR_STOP=1 -d recommendation_fatigue <<'SQL'
\copy videos FROM 'data/video_features_basic_1k.csv' WITH (FORMAT csv, HEADER true)
\copy interactions FROM 'data/log_standard_4_08_to_4_21_1k.csv' WITH (FORMAT csv, HEADER true)
\copy interactions FROM 'data/log_standard_4_22_to_5_08_1k.csv' WITH (FORMAT csv, HEADER true)
SQL
```

3. Check for `COPY 4371868`, `COPY 5055984` and `COPY 6657061` in that order. Each import appends rows, so run the import only once.
4. Run the [validation queries](SQL/02_data_validation.sql), then the [cleaning script](SQL/03_data_cleaning.sql). The latter creates or replaces the seven views and checks the results.

```bash
psql -X -v ON_ERROR_STOP=1 -d recommendation_fatigue -f SQL/02_data_validation.sql
psql -X -v ON_ERROR_STOP=1 -d recommendation_fatigue -f SQL/03_data_cleaning.sql
```

The cleaning checks should report 11,202,839 rows, the same number of distinct interaction keys, 1,000 users and 30 dates from 2022-04-08 through 2022-05-07.

5. Build the seven views in the [feature engineering script](SQL/04_feature_engineering.sql). This command selects only the view definitions so the full interaction previews stay out of the terminal.

```bash
sed -n '/^CREATE OR REPLACE VIEW /,/;[[:space:]]*$/p' SQL/04_feature_engineering.sql |
  psql -X -v ON_ERROR_STOP=1 -d recommendation_fatigue
```

6. Run the [final validation queries](SQL/04_feature_engineering.sql#L1734-L2131). The first check should report 11,202,839 unique interaction keys and 11,201,922 distinct exposure occasions. The last two checks should report zero discrepancies.

```bash
sed -n '/^-- 5[.] Final Analytical Dataset Validation/,$p' SQL/04_feature_engineering.sql |
  psql -X -v ON_ERROR_STOP=1 -d recommendation_fatigue
```

</details>

**Dataset credit** · Chongming Gao et al., [KuaiRand](https://doi.org/10.1145/3511808.3557624), CIKM 2022. [Dataset and downloads](https://zenodo.org/records/10439422).
