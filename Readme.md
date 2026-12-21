# Recommendation Fatigue

**Does engagement change when the same creator appears repeatedly in someone’s feed during a single day?**

This project is in progress. The work so far covers loading the KuaiRand-1K data into PostgreSQL and checking how reliably the logs capture repeat recommendations. The raw tables remain unchanged. No cleaned dataset or results on recommendation fatigue have been produced.

## What the SQL does so far

| Script | Work performed |
| --- | --- |
| [01_create_tables.sql](SQL/01_create_tables.sql) | Created the `videos` and `interactions` tables to match the source CSVs. |
| [02_data_validation.sql](SQL/02_data_validation.sql) | Checked catalog coverage, duplicate records, engagement fields and timestamps. Documented the findings and the reasoning behind the cleaning decisions. |
| [03_data_cleaning.sql](SQL/03_data_cleaning.sql) | Rechecked video and creator counts and confirmed that every `video_id` is unique and non-null. This script currently runs a single read-only query. |

## Data imported

The two standard recommendation logs from [KuaiRand-1K](https://kuairand.com/) contain **11,713,045 interactions** from **1,000 users** across 31 days, April 8 through May 8, 2022. Three files were loaded into PostgreSQL.

| Source file | Rows | PostgreSQL table |
| --- | ---: | --- |
| `log_standard_4_08_to_4_21_1k.csv` | 5,055,984 | `interactions` |
| `log_standard_4_22_to_5_08_1k.csv` | 6,657,061 | `interactions` |
| `video_features_basic_1k.csv` | 4,371,868 | `videos` |

## What the checks revealed

### How many recommendations happened at the same time?

On April 26, the log recorded 11 videos from one creator for the same user at a single timestamp. Just 5.816 seconds later, it recorded eight videos from that creator. Seven appeared in both groups.

That’s **19 rows, 12 distinct videos and two timestamps**. The timestamps alone cannot establish the order of videos within either group.

The [timestamp checks](SQL/02_data_validation.sql#L1022-L1248) found multiple videos in 92.21% of all user–timestamp groups. Every user had at least one such group. Multiple videos **from the same creator** at the same instant were much rarer, appearing in 573 of 11,610,877 user–creator–timestamp groups.

### Did the catalog match the logs?

The [catalog checks](SQL/02_data_validation.sql#L1-L262) found 4,371,868 unique videos from 1,407,475 creators. Every interaction matched a video through `video_id`. The catalog contained 1,915 videos that never appeared in the standard logs.

Duration was missing for 573,057 videos (13.11%). Three picture formats accounted for 94.61% of those missing values. Tags were missing for 137,484 videos (3.14%). Only 0.09% of the catalog lacked both fields.

### Were repeated records identical?

The [duplicate investigation](SQL/02_data_validation.sql#L263-L817) compared distinct counts across different sets of columns. These queries did not delete or update any rows.

| Fields compared | Distinct records | Finding |
| --- | ---: | --- |
| All 19 interaction fields | 11,618,821 | 94,224 rows were exact duplicates. |
| All except `hourmin` | 11,612,501 | 6,320 more pairs matched when the recorded time field was ignored. |
| Also excluding `interaction_date` | 11,611,979 | Another 522 pairs matched. |
| Only `user_id`, `video_id` and `time_ms` | 11,611,825 | 154 pairs shared these identifiers but disagreed on other fields. |

The [154 conflicting pairs](SQL/02_data_validation.sql#L1415-L1511) involved 125 users. Play time differed in 121 pairs, the long-view flag in 33 and time spent in comments in 25. Some pairs differed on more than one measure.

### Were the engagement fields consistent?

The [engagement checks](SQL/02_data_validation.sql#L818-L1021) found no SQL nulls across the 19 interaction fields. All nine binary indicators contained only 0 or 1. Play times and durations were never negative.

- **2,338,276 interactions** recorded zero play time. The logs alone cannot confirm whether the user deliberately skipped the video.
- **937,643 interactions** recorded zero duration. Of those, 671,012 still recorded positive play time.
- **1,769,130 interactions** with a positive duration recorded more play time than the video’s length. The logs do not explain why.

### Did the recorded dates agree with the timestamps?

The [date checks](SQL/02_data_validation.sql#L1249-L1414) converted `time_ms` to local time in `Asia/Shanghai` and compared the resulting date with `interaction_date`. In all 82,817 mismatches, the recorded date was exactly one day ahead. Of those mismatches, 99.27% occurred during the hour before midnight.

This matters for a daily exposure count. A recommendation logged under the following day can appear to be the first of that day even if the same creator appeared minutes earlier.

<details>
<summary>Reproduce the import and validation checks</summary>

Use a running PostgreSQL server, `psql` and a role that can create a database. The commands below were tested with PostgreSQL 18.1. Allow several GB of disk space for tables and temporary sorts.

1. Download [KuaiRand-1K.tar.gz](https://zenodo.org/records/10439422/files/KuaiRand-1K.tar.gz) and extract it. Copy the three CSVs listed above into `data/` at the repository root. Git ignores these local files.
2. From the repository root, run the following in Bash or Zsh against a fresh database. The [schema](SQL/01_create_tables.sql) follows CSV column order, so the source field `date` loads into `interaction_date`.

```bash
createdb recommendation_fatigue
psql -X -v ON_ERROR_STOP=1 -d recommendation_fatigue -f SQL/01_create_tables.sql

psql -X -v ON_ERROR_STOP=1 -d recommendation_fatigue <<'SQL'
\copy videos FROM 'data/video_features_basic_1k.csv' WITH (FORMAT csv, HEADER true)
\copy interactions FROM 'data/log_standard_4_08_to_4_21_1k.csv' WITH (FORMAT csv, HEADER true)
\copy interactions FROM 'data/log_standard_4_22_to_5_08_1k.csv' WITH (FORMAT csv, HEADER true)
SQL
```

3. Check for `COPY 4371868`, `COPY 5055984` and `COPY 6657061` in that order. Each import appends rows. Once the data is loaded, rerun only the read-only checks below.

```bash
psql -X -v ON_ERROR_STOP=1 -d recommendation_fatigue -f SQL/02_data_validation.sql
psql -X -v ON_ERROR_STOP=1 -d recommendation_fatigue -f SQL/03_data_cleaning.sql
```

</details>

**Dataset credit** · Chongming Gao et al., [KuaiRand](https://doi.org/10.1145/3511808.3557624), CIKM 2022. [Dataset and downloads](https://zenodo.org/records/10439422).
