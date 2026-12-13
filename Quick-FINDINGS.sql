DROP SCHEMA IF EXISTS Notquick cascade;
DROP SCHEMA IF EXISTS Quick cascade;
CREATE SCHEMA Notquick;
CREATE SCHEMA Quick;
--Here with the search path i just fill the scheama with th station table and fill it with the data all i do under goes for the schema until i change it
SET Search_Path TO Notquick;
CREATE TABLE Stations (
    station_id  VARCHAR(11) NOT NULL PRIMARY KEY,
    station_name VARCHAR(255) NOT NULL,
    country VARCHAR(255) NOT NULL,
    elevation_m NUMERIC(6,1) NOT NULL
);

CREATE TABLE Daily_Temperatures (
    station_id VARCHAR(11) NOT NULL REFERENCES Stations(station_id),
    observation_date DATE NOT NULL,
    tmin_c NUMERIC(4,1) NOT NULL,
    tmax_c NUMERIC(4,1) NOT NULL,
    PRIMARY KEY (station_id, observation_date)
);
COPY Stations FROM 'C:\DATA\stations.csv' WITH (FORMAT CSV, HEADER TRUE);
COPY Daily_Temperatures FROM 'C:\DATA\daily_temperatures.csv' WITH (FORMAT CSV, HEADER TRUE);
--With like include all the foreign keys doesnt pass so i have to write manually 
SET Search_path TO Quick;
CREATE TABLE Stations (LIKE Notquick.Stations INCLUDING ALL);
CREATE TABLE Daily_Temperatures (LIKE Notquick.Daily_Temperatures INCLUDING ALL);
Alter table Daily_Temperatures
     Add FOREIGN KEY (station_id) REFERENCES Stations(station_id);

Insert into Stations Select * from Notquick.Stations;
Insert into Daily_Temperatures Select * from Notquick.Daily_Temperatures;
--Here i use this index for q3q4q5 and i have to use the include because if the query wants them and even if i where to use the index it would have to go back to the table to get them and that would be a waste of time so i include them in the index
--I use the country first to clear most of the data bacause countries are not that many 
Create Index idx_station_elevation
    On Stations(country,elevation_m)
    Include (station_id,station_name);
--This is partial index because i only filter with the tmaxc 
Create Index idx_hot 
    On Daily_Temperatures(station_id,tmax_c,observation_date)
    where tmax_c > 30;
Create Index cold_days
    On Daily_Temperatures(station_id,tmin_c,observation_date)
    where tmin_c < 0;

--VACUUM ANALYZE updates the statistics the optimizer uses to pick a plan and marks the table pages as all-visible,
--so an Index Only Scan can answer from the index without going to the table (Heap Fetches: 0)
--(run this one on its own, VACUUM cannot run inside a transaction)
VACUUM ANALYZE Notquick.Stations, Notquick.Daily_Temperatures, Quick.Stations, Quick.Daily_Temperatures;
--Here i just let them because i want to see the results and under that i do the constants with them i only use them to mark the tim e

SELECT s.country,
    COUNT(*) AS num_records
FROM daily_temperatures d
JOIN stations s ON s.station_id = d.station_id
GROUP BY s.country
ORDER BY s.country;

SELECT s.country,
    EXTRACT(YEAR FROM d.observation_date)::int AS obs_year,
    COUNT(*) AS num_records
FROM daily_temperatures d
JOIN stations s ON s.station_id = d.station_id
GROUP BY s.country, obs_year
ORDER BY s.country, obs_year;

Select Count(*) as num_records
From daily_temperatures d
Join stations s on s.station_id=d.station_id
Where s.country='Italy'
And d.observation_date <DATE '2023-01-01'
AND d.tmax_c>30;

Select Count(*)as total_records
From daily_temperatures d
Join stations s on s.station_id=d.station_id
Where s.country='Germany'
and s.elevation_m between 100 and 1000
and d.observation_date between DATE '2022-01-01' and DATE '2022-12-31'
and d.tmin_c<0;

Select s.station_id,s.station_name,count(*) as hot_days_count
From daily_temperatures d
Join stations s on s.station_id=d.station_id
Where s.country='Spain'
and d.tmax_c>30
and d.observation_date between DATE '2020-01-01' and DATE '2024-12-31'
Group by s.station_id,s.station_name
Order by hot_days_count desc ,s.station_id ASC
Limit 1;--Here i take only the first because it will be the biggest and the stationid that has the the smallest id if there is a tie
--I choose the public schema first 
Create Table if not exists public.bench_results(
    id bigserial primary key,
    scenario text,
    schema_name text,
    round_no int,
    query_no int,
    exec_no      int,
    params       text,
    rows_out     bigint,
    ms           numeric(12,3),
    run_at       timestamptz DEFAULT now()
);
Create or replace procedure public.run_benchmark(p_schema text,p_scenario text,p_rounds int DEFAULT 2)

LANGUAGE plpgsql
AS $$
DECLARE
    q1 CONSTANT text :=
        'SELECT s.country, COUNT(*) AS num_records
        FROM daily_temperatures d JOIN stations s ON s.station_id = d.station_id
        GROUP BY s.country ORDER BY s.country';
    q2 CONSTANT text :=
        'SELECT s.country, EXTRACT(YEAR FROM d.observation_date)::int AS obs_year, COUNT(*) AS num_records
        FROM daily_temperatures d JOIN stations s ON s.station_id = d.station_id
        GROUP BY s.country, obs_year ORDER BY s.country, obs_year';
    q3 CONSTANT text :=
        'SELECT COUNT(*) AS num_records
        FROM daily_temperatures d JOIN stations s ON s.station_id = d.station_id
        WHERE s.country = %L AND d.observation_date < %L::date AND d.tmax_c > %s';
    q4 CONSTANT text :=
        'SELECT COUNT(*) AS num_records
        FROM daily_temperatures d JOIN stations s ON s.station_id = d.station_id
        WHERE s.country = %L AND s.elevation_m BETWEEN %s AND %s
            AND d.observation_date >= %L::date AND d.observation_date < %L::date
            AND d.tmin_c < %s';
    q5 CONSTANT text :=
        'SELECT d.station_id, s.station_name, COUNT(*) AS hot_days
        FROM daily_temperatures d JOIN stations s ON s.station_id = d.station_id
        WHERE s.country = %L AND d.tmax_c > %s
            AND d.observation_date >= %L::date AND d.observation_date < %L::date
        GROUP BY d.station_id, s.station_name
        ORDER BY hot_days DESC, d.station_id ASC LIMIT 1';
    p    record;
    r    int;
    i    int;
    n       bigint;
    t0   timestamptz;
    sql  text;
    prm  text;
BEGIN--ΞΕΚΙΝΑΕΙ Η ΣΥΝΑΡΤΗΣΗ
--Function that postgres gives to change a setting
PERFORM set_config('search_path', p_schema, true);
For r in 1..p_rounds loop 
     --Query 1
    FOR i in 1..10 loop
        t0 := clock_timestamp(); 
        execute q1;
        GET DIAGNOSTICS n = ROW_COUNT;--BAZW STHN SYNARTHSH TA VALUES GIA NA TREJEI 
        INSERT INTO public.bench_results(scenario, schema_name, round_no, query_no, exec_no, params, rows_out, ms)
        VALUES(p_scenario,p_schema,r,1,i,'-',n,
               EXTRACT(EPOCH FROM clock_timestamp() - t0) * 1000);

    END LOOP;
     FOR i in 1..10 LOOP
            t0 := clock_timestamp();
            EXECUTE q2;
            GET DIAGNOSTICS n = ROW_COUNT;
            INSERT INTO public.bench_results(scenario, schema_name, round_no, query_no, exec_no, params, rows_out, ms)
            VALUES (p_scenario, p_schema, r, 2, i, '-', n,
                    EXTRACT(EPOCH FROM clock_timestamp() - t0) * 1000);
        END LOOP;

        -- ---------- Q3 x10 : (χώρα, πριν από ημερομηνία, tmax >) ----------
        i := 0;
        FOR p IN SELECT * FROM (VALUES
                ('Italy',          DATE '2023-01-01', 30),
                ('Spain',          DATE '2022-01-01', 32),
                ('Greece',         DATE '2024-01-01', 35),
                ('France',         DATE '2021-07-01', 30),
                ('Germany',        DATE '2023-01-01', 30),
                ('Austria',        DATE '2024-07-01', 30),
                ('United Kingdom', DATE '2023-01-01', 30),
                ('Sweden',         DATE '2025-01-01', 30),
                ('Finland',        DATE '2022-07-01', 30),
                ('Norway',         DATE '2024-01-01', 30)
             ) v(country, before_date, tmax)--i give name to the values
        LOOP
            i   := i + 1;--counter: which execution (1..10)
            sql := format(q3, p.country, p.before_date, p.tmax);--format fills the gaps of q3 with the values
            prm := format('%s, <%s, tmax>%s', p.country, p.before_date, p.tmax);--description of the values, saved with the time
            t0  := clock_timestamp();
            EXECUTE sql;
            GET DIAGNOSTICS n = ROW_COUNT;
            INSERT INTO public.bench_results(scenario, schema_name, round_no, query_no, exec_no, params, rows_out, ms)
            VALUES (p_scenario, p_schema, r, 3, i, prm, n,
                    EXTRACT(EPOCH FROM clock_timestamp() - t0) * 1000);
        END LOOP;

        -- ---------- Q4 x10 : (χώρα, υψόμετρο από-έως, έτος, tmin <) ----------
        i := 0;
        FOR p IN SELECT * FROM (VALUES
                ('Germany',        100, 1000, 2022,   0),
                ('Austria',        200, 1000, 2021,  -5),
                ('Spain',          500, 1500, 2023,   0),
                ('Sweden',           0,  300, 2020, -10),
                ('Finland',         50,  500, 2024, -15),
                ('Norway',           0,  500, 2022,  -5),
                ('France',         100, 1000, 2021,   0),
                ('Italy',            0,  500, 2023,   0),
                ('Greece',           0,  300, 2024,   0),
                ('United Kingdom',   0,  200, 2020,  -2)
            ) v(country, elev_from, elev_to, yr, tmin)
        LOOP
            i   := i + 1;
            sql := format(q4, p.country, p.elev_from, p.elev_to,
                    make_date(p.yr, 1, 1), make_date(p.yr + 1, 1, 1), p.tmin);
            prm := format('%s, %s-%s m, %s, tmin<%s', p.country, p.elev_from, p.elev_to, p.yr, p.tmin);
            t0  := clock_timestamp();
            EXECUTE sql;
            GET DIAGNOSTICS n = ROW_COUNT;
            INSERT INTO public.bench_results(scenario, schema_name, round_no, query_no, exec_no, params, rows_out, ms)
            VALUES (p_scenario, p_schema, r, 4, i, prm, n,
                    EXTRACT(EPOCH FROM clock_timestamp() - t0) * 1000);
        END LOOP;

        -- ---------- Q5 x10 : (χώρα, tmax >, από έτος, έως έτος) ----------
        i := 0;
        FOR p IN SELECT * FROM (VALUES
                ('Spain',          30, 2020, 2024),
                ('Italy',          35, 2021, 2023),
                ('Greece',         36, 2020, 2024),
                ('France',         30, 2022, 2022),
                ('Germany',        30, 2020, 2024),
                ('Austria',        30, 2021, 2024),
                ('United Kingdom', 30, 2020, 2022),
                ('Sweden',         30, 2023, 2024),
                ('Finland',        30, 2020, 2024),
                ('Norway',         30, 2021, 2022)
            ) v(country, tmax, y_from, y_to)
        LOOP
            i   := i + 1;
            sql := format(q5, p.country, p.tmax,
                        make_date(p.y_from, 1, 1), make_date(p.y_to + 1, 1, 1));
            prm := format('%s, tmax>%s, %s-%s', p.country, p.tmax, p.y_from, p.y_to);
            t0  := clock_timestamp();
            EXECUTE sql;
            GET DIAGNOSTICS n = ROW_COUNT;
            INSERT INTO public.bench_results(scenario, schema_name, round_no, query_no, exec_no, params, rows_out, ms)
            VALUES (p_scenario, p_schema, r, 5, i, prm, n,
                    EXTRACT(EPOCH FROM clock_timestamp() - t0) * 1000);
        END LOOP;

    END LOOP;
END;
$$;--Edw to view pou kanw einai mesa sto pulci schema apouhkeyei query me onoma 
Create or replace view public.bench_summary as 
Select b.scenario,b.query_no,
COUNT(*) as executions,
round(sum(b.ms),1)as total_ms,
round(avg(b.ms),1) as avg_ms,
round(min(b.ms),1) as min_ms,
round(max(b.ms),1) as max_ms
From public.bench_results b 
Where b.round_no=(Select max(x.round_no) From public.bench_results x where x.scenario=b.scenario)
Group by b.scenario,b.query_no;

--Run the benchmark on both versions (2 rounds each, the view keeps the last round)
CALL public.run_benchmark('notquick', 'without indexes');
CALL public.run_benchmark('quick', 'with indexes');

--Time per query
SELECT * FROM public.bench_summary ORDER BY scenario, query_no;

--Total time of the script per version
SELECT scenario, SUM(total_ms) AS script_ms
FROM public.bench_summary
GROUP BY scenario;
--THE EXPLAIN HERE VIEWS THE WAY THAT THE QUERY WILL BE EXECUTED HOW THE TABLE WILL BE READ HOW THE JOIN WILL HAPPEN 
--It onlye does the estimation and analyze runs it and puts the real time 
--buffer output the total number of pages 8kb will be used for this 
EXPLAIN (ANALYZE, BUFFERS)
SELECT s.country, COUNT(*) AS num_records
FROM daily_temperatures d
JOIN stations s ON s.station_id = d.station_id
GROUP BY s.country
ORDER BY s.country;

EXPLAIN (ANALYZE, BUFFERS)
SELECT s.country, EXTRACT(YEAR FROM d.observation_date)::int AS obs_year, COUNT(*) AS num_records
FROM daily_temperatures d
JOIN stations s ON s.station_id = d.station_id
GROUP BY s.country, obs_year
ORDER BY s.country, obs_year;

EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) AS num_records
FROM daily_temperatures d
JOIN stations s ON s.station_id = d.station_id
WHERE s.country = 'Italy'
  AND d.observation_date < DATE '2023-01-01'
  AND d.tmax_c > 30;

EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) AS num_records
FROM daily_temperatures d
JOIN stations s ON s.station_id = d.station_id
WHERE s.country = 'Germany'
  AND s.elevation_m BETWEEN 100 AND 1000
  AND d.observation_date >= DATE '2022-01-01'
  AND d.observation_date <  DATE '2023-01-01'
  AND d.tmin_c < 0;

EXPLAIN (ANALYZE, BUFFERS)
SELECT d.station_id, s.station_name, COUNT(*) AS hot_days
FROM Daily_Temperatures d
JOIN stations s ON s.station_id = d.station_id
WHERE s.country = 'Spain'
  AND d.tmax_c > 30
  AND d.observation_date >= DATE '2020-01-01'
  AND d.observation_date <  DATE '2025-01-01'
GROUP BY d.station_id, s.station_name
ORDER BY hot_days DESC, d.station_id ASC
LIMIT 1;
ALTER SYSTEM RESET ALL;
SHOW shared_buffers;
SHOW max_parallel_workers_per_gather;
--Here the vacuum help to clean the data that was previously deleted or updated because postgres doents erase them 
--But because i havent remove anything so i only learns what how to pick correct from seq scan andindexs
VACUUM(ANALYSE) Notquick.stations;
VACUUM(ANALYSE) Notquick.daily_temperatures;
SET search_path  to Notquick;

SELECT relname, relpages, reltuples::bigint
FROM pg_class WHERE oid IN ('notquick.daily_temperatures'::regclass, 'notquick.stations'::regclass);
--Εδω το pg class ειναι τςη postgres relname Ονομα αντικειμενου και relpage ποσες σελιδες πιανει
--Reltupls ποσες γραμμες εχει  και το regclass ειναι για να διαχωριζει γιατι stations υπαρχει και στο quick kai notquick
SELECT attname, n_distinct, correlation
FROM pg_stats
WHERE schemaname = 'notquick' AND tablename = 'daily_temperatures';
ALTER SYSTEM SET shared_buffers to '1GB';
--I INCREASE THE SIZE OF RAM TO HAVE MORE CACHE HIT AND LET RDUCE THE TIMES THAT I HAVE TO USE THE DISK 
SHOW shared_buffers;

Set search_path to notquick;

Ερώτημα 3 : μεγαλύτερος παραλληλισμός
-- max_parallel_workers_per_gather : workers ανά κόμβο Gather (προεπ. 2)
-- max_parallel_workers            : συνολικό όριο workers (προεπ. 8)
-- max_worker_processes            : όριο background processes (προεπ. 8,
--                                    αλλαγή του θέλει επανεκκίνηση)
-- =====================================================================
ALTER SYSTEM SET max_parallel_workers_per_gather TO 4;   -- ~ φυσικοί πυρήνες
ALTER SYSTEM SET max_parallel_workers TO 8;
SELECT pg_reload_conf();     
SHOW max_parallel_workers_per_gather;

SET search_path TO notquick;

ALTER SYSTEM SET max_parallel_workers_per_gather TO 4;   -- ~ φυσικοί πυρήνες
ALTER SYSTEM SET max_parallel_workers TO 8;
SELECT pg_reload_conf();     -- αρκεί reload για αυτές τις δύο ρυθμίσεις
SHOW max_parallel_workers_per_gather;

SET search_path TO notquick;
DROP SCHEMA IF EXISTS v3_part CASCADE;
CREATE SCHEMA v3_parts;
Set search_path to v3_parts;
CREATE TABLE stations (LIKE v1_noidx.stations INCLUDING ALL);
INSERT INTO stations SELECT * FROM v1_noidx.stations;
CREATE TABLE daily_temperatures (
    station_id        VARCHAR(11)  NOT NULL REFERENCES stations(station_id),
    observation_date  DATE         NOT NULL,
    tmin_c            NUMERIC(4,1) NOT NULL,
    tmax_c            NUMERIC(4,1) NOT NULL,
    PRIMARY KEY (station_id, observation_date)
) PARTITION BY RANGE (observation_date);--to kanei inherit apo ton megalo 
CREATE TABLE daily_temperatures_2020 PARTITION OF daily_temperatures
    FOR VALUES FROM ('2020-01-01') TO ('2021-01-01');
CREATE TABLE daily_temperatures_2021 PARTITION OF daily_temperatures
    FOR VALUES FROM ('2021-01-01') TO ('2022-01-01');
CREATE TABLE daily_temperatures_2022 PARTITION OF daily_temperatures
    FOR VALUES FROM ('2022-01-01') TO ('2023-01-01');
CREATE TABLE daily_temperatures_2023 PARTITION OF daily_temperatures
    FOR VALUES FROM ('2023-01-01') TO ('2024-01-01');
CREATE TABLE daily_temperatures_2024 PARTITION OF daily_temperatures
    FOR VALUES FROM ('2024-01-01') TO ('2025-01-01');
INSERT INTO daily_temperatures SELECT * FROM v1_noidx.daily_temperatures;
--Ta partition bohuane kai sto vacum 

VACUUM (ANALYZE) stations;
VACUUM (ANALYZE) daily_temperatures_2020, daily_temperatures_2021, daily_temperatures_2022,
                 daily_temperatures_2023, daily_temperatures_2024;
ANALYZE daily_temperatures;   -- στατιστικά και για τον γονέα
--edw leei apo poion kanei inherit ti oria exei  to megeuos toy partition se byte 
SELECT c.relname                                AS partition,
       pg_get_expr(c.relpartbound, c.oid)       AS bounds,
       c.reltuples::bigint                      AS est_rows,
       pg_size_pretty(pg_relation_size(c.oid))  AS heap_size
FROM pg_inherits i
JOIN pg_class c ON c.oid = i.inhrelid
WHERE i.inhparent = 'v3_part.daily_temperatures'::regclass
ORDER BY c.relname;