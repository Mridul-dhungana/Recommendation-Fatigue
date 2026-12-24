# Recommendation Fatigue

**Does engagement change when the same creator appears repeatedly in someone’s feed during a single day?**

The cleaned [KuaiRand-1K](https://kuairand.com/) dataset contains **11,202,839 interactions from 1,000 users over 30 days**, April 8 through May 7, 2022. The PostgreSQL view `interactions_analytical` has one row per unique combination of user, video and timestamp in milliseconds.

**Project status** · Import, validation and interaction cleaning are complete. The next step is to link videos to creators and compare engagement across successive appearances. Whether engagement declines with repetition remains an open question.

## Why counting recommendations is tricky

On April 26 at 08:41:02.009 Shanghai time, the log recorded **11 videos from one creator** for a single user. Just 5.816 seconds later, it recorded eight videos from that creator. Seven appeared in both groups.

That gives three different counts for the same sequence.

| What we count | Result |
| --- | ---: |
| Video records across both timestamps | 19 |
| Distinct videos | 12 |
| Distinct times the creator appeared in the log | 2 |

The timestamps cannot establish which of the 11 videos came first. For the planned analysis, videos from the same creator logged for the same user at the same millisecond will share one exposure number. The cleaned view keeps the video rows so each video’s engagement remains available.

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

## Next analysis

Join `interactions_analytical` to `videos` on `video_id` to obtain `author_id`. Verify that the join preserves the interaction count, then number each creator’s appearances separately for each user and local day. Compare engagement by appearance number, reporting how many users and exposure occasions contribute at each position.

Users who reach a tenth appearance may differ from those who see a creator only once. Any observed decline would describe an association. Establishing that repeated recommendations caused fatigue would require additional evidence.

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

The last query should report 11,202,839 rows, the same number of distinct interaction keys, 1,000 users and 30 dates from 2022-04-08 through 2022-05-07.

</details>

**Dataset credit** · Chongming Gao et al., [KuaiRand](https://doi.org/10.1145/3511808.3557624), CIKM 2022. [Dataset and downloads](https://zenodo.org/records/10439422).
