DROP SCHEMA IF EXISTS Notquick cascade;
DROP SCHEMA IF EXISTS Quick_V1 cascade;
CREATE SCHEMA Notquick;
CREATE SCHEMA Quick;
--Here with the search path i just fill the scheama with th station table and fill it with the data all i do under goes for the schema until i change it
SET Search_Path TO Notquiuck;
CREATE TABLE Stations (
    station_id  VARCHAR(11)NOT NULL PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    station_name VARCHAR(255) NOT NULL,
    country VARCHAR(255) NOT NULL,
    elevation_m NUMERIC(6,1) NOT NULL,
);

CREATE TABLE Daily_Temperatures (
    station_id int NOT NULL FOREIGN KEY REFERENCES Stations(station_id),
    observation_date DATE NOT NULL,
    tmin_c NUMERIC(4,1) NOT NULL,
    tmax_c NUMERIC(4,1) NOT NULL,
    PRIMARY KEY (station_id, observation_date),
);
Copy Stations from 'C:\Users\NOAA-dataset-2020-2024\stations.csv' WITH (FORMAT CSV, HEADER TRUE)
Copy Daily_Temperatures From  'C:\Users\NOAA-dataset-2020-2024\daily_temperatures.csv' WITH (FORMAT CSV, HEADER TRUE)
--With like include all the foreign keys doesnt pass so i have to write manually 
SET Search_path TO Quick;
CREATE TABLE Stations (LIKE Notquick.Stations including all);
CREATE TABLE Daily_Temperatures (LIKE Notquick.Daily_Temperatures including all);
Alter table Daily_Temperatures
     Add FOREIGN station_id REFERENCES Quick.Stations(station_id);

Insert into Stations Select * from Notquick.Stations;
Insert into Daily_Temperatures Select * from Notquick.Daily_Temperatures;
--Here i use this index for q3q4q5 and i have to use the include because if the query wants them and even if i where to use the index it would have to go back to the table to get them and that would be a waste of time so i include them in the index
--I use the country first to clear most of the data bacause countries are not that many 
Create Index idx_stattion_elevation
    On Stations(country,elevation_m)
    Include (station_id,station_name);
--This is partial index because i only filter with the tmaxc 
Create Index idx_hot 
    On Daily_Temperatures(station_id,tmax_c,observation_date)
    where tmax_c > 30
Create Index cold_days
    On Daily_Temperatures(station_id,tmin_c,observation_date)
    where tmin_c < 0;
--Here i just mentiom the optimiizer to look every query in this schema only by the indexes that i have used and is index scan only besause i  have every part that a query might need  
-- i dont use the tid to look for it in the page
Vacum Analyze Stations,Daily_Temperatures;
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

Select s.country,
    EXTRACT(YEAR FROM d.observation_date)::int AS obs_year,
    COUNT(*)AS num_records
From daily_temperatures d
Join stations s on s.station_id=d.station_id
Where s.country='Italy'
And d.observation_date <DATE '2023-01-01'
AND tmax_c>30

Select Count(*)as total_records
From daily_temperatures d
Join stations s on s.station_id=d.station_id
Where s.country='Germany'
and elevation_m between  100 and 1000
and d.observation_date between DATE '2022-01-01' and DATE '2022-12-31'
and d.tmin_c<0

Select s.station_id,s.station_name,count(*) as hot_days_count
From daily_temperatures d
Join stations s on s.station_id=d.station_id
Where s.country='Spain'
and d.tmax_c>30
and d.observation_date between DATE '2021-06-01' and DATE '2025-01-01'
Group by s.station_id,s.station_name
Order by hot_days_count desc ,d.station_id ASC
Limit 1;--I take only the first because it will be the biggest and the stationid that has the the smallest id if there is a tie