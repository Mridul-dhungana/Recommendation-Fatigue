
SELECT current_database();
Create Table videos(
	video_id BIGINT,
	author_id BIGINT,
	video_type TEXT,
	upload_dt  TEXT,
	upload_type TEXT,
	visible_status NUMERIC,
	video_duration NUMERIC,
	server_width NUMERIC,
	server_height NUMERIC,
	music_id BIGINT, 
	music_type NUMERIC,
	tag TEXT
);

-- Creating the table schema for importing interaction files 
CREATE TABLE interactions (
	user_id BIGINT,
	video_id BIGINT,
	interaction_date DATE,
	hourmin INTEGER,
	time_ms	BIGINT, 
	is_click SMALLINT,
	is_like SMALLINT,
	is_follow SMALLINT,
	is_comment SMALLINT,
	is_forward SMALLINT,
	is_hate SMALLINT,
	long_view SMALLINT,
	play_time_ms BIGINT,
	duration_ms BIGINT,
	profile_stay_time BIGINT,
	comment_stay_time	BIGINT,
	is_profile_enter SMALLINT,
	is_rand	SMALLINT, 
	tab SMALLINT
);