* ------------------------------------------------------------------------------
* Project: Transport Tech
* Purpose: Prepare data from master data for congestion estimation
* Author: Milena Almagro
* ------------------------------------------------------------------------------

global stem : env OPT_TRANS_PATH
display "$stem"

//////// Generate ini_ca end_ca to edge crosswalk //////////////////////////////
use "$stem/data/main/adjacency_matrix_long", clear
rename ca_o ini_ca
rename ca_d end_ca
*drop if ini_ca == end_ca
egen edge = group(ini_ca end_ca)
drop ind
save "$stem/data/congestion/ca_to_edge_crosswalk", replace

//////////////////////////// Clean weather data ////////////////////////////////
import delimited "$stem/data/raw/hourly - chicago 2020-01-02 to 2020-01-31.csv", clear

* Categorize precipoitation type
split preciptype, parse(,) generate(newpreciptype)
gen precip_rain = (newpreciptype1 == "rain")
gen precip_snow = (newpreciptype2 == "snow")

drop preciptype newpreciptype1 newpreciptype2

* Construct date
gen year = 2020
gen month = 1
gen day = substr(datetime,9,2)
destring day, replace
gen hour = substr(datetime,12,2)
destring hour, replace
drop datetime

gen double datetime = mdyhms(month,day,year,hour, 0,0)
format date %tc
gen date = dofc(datetime)
gen dow = dow(date)
replace dow = 7 if dow == 0

gen weekday = (dow <=5)

egen how = group(hour weekday)

* Collapse at the hour-of-the-week
collapse temp feelslike dew humidity precip precipprob precip_rain precip_snow snow snowdepth windgust windspeed winddir sealevelpressure cloudcover visibility solarradiation solarenergy uvindex severerisk hour weekday, by(how)

save "$stem/data/congestion/weather_clean", replace

//////////////////////////// Clean flow data ///////////////////////////////////
use "$stem/data/main/congestion_data_at_edge_level_counts_cars_tnp_taxi_bus_jan2020_REMOVE_NORMALIZATION_carcapacity_addmissingmshares_v6", clear

rename pickupcommunityarea ini_ca
rename dropoffcommunityarea end_ca

* Drop trips that end and start at same CA
* drop if ini_ca == end_ca
drop if hour == .

* Rename 
rename count_car_normalized count_cars
rename count_taxi_normalized count_taxis
rename count_tnp_normalized count_tnp
rename count_bus_flows_normalized count_buses

* Replace missing
replace count_cars = 0 if count_cars == .
replace count_buses = 0 if count_buses == .
replace count_taxis = 0 if count_taxis == .
replace count_tnp = 0 if count_tnp == .

drop if ini_ca == .
drop if end_ca == . 
drop if hour == .
drop if weekday == .
*drop if ini_ca == end_ca

* Take average distance
bysort ini_ca end_ca: egen mean_tripmiles_bus_realtime = mean(tripmiles_bus)
bysort ini_ca end_ca: egen mean_tripmiles_bus_google = mean(tripmiles_bus_ggmaps)
bysort ini_ca end_ca: egen mean_tripmiles_car_google = mean(tripmiles_car)
bysort ini_ca end_ca: egen mean_tripmiles_car_realtime = mean(tripmiles_tnp)

* Generate speed but fixing distance
gen speed_bus_realtime = mean_tripmiles_bus_realtime*1609/tripseconds_bus
gen speed_bus_google = mean_tripmiles_bus_google*1609/tripseconds_bus_ggmaps 
gen speed_car_google = mean_tripmiles_car_google*1609/tripseconds_car
gen speed_car_realtime = mean_tripmiles_car_realtime*1609/tripseconds_tnp

preserve
collapse speed_bus_google speed_car_google [aweight = market_size], by(hour weekday)
gen speed_bus_km_h =  speed_bus_google*3.6
gen speed_car_km_h =  speed_car_google*3.6
drop speed_bus_google
save "$stem/data/congestion/average_bus_speed_by_how", replace
export delimited "$stem/data/congestion/average_bus_speed_by_how", replace
restore

* Rename tripseconds*
rename tripseconds_bus time_bus_realtime
rename tripseconds_bus_ggmaps time_bus_google
rename tripseconds_car time_car_google
rename tripseconds_tnp time_car_realtime
*rename notraffic_s time_freeflow

* Rename tripmiles
rename tripmiles_bus miles_bus_realtime
rename tripmiles_bus_ggmaps miles_bus_google
rename tripmiles_car miles_car_google
rename tripmiles_tnp miles_car_realtime

* Generate total car counts
gen count_total_cars = count_cars + count_taxis + count_tnp
drop count_all_cars_normalized

* Generate flows including a-a edges
gen ind = (ini_ca == end_ca)
bysort ini_ca hour weekday (ind): gen count_total_cars_oo = count_total_cars[_N]
bysort end_ca hour weekday (ind): gen count_total_cars_dd = count_total_cars[_N]
gen flow_car_od = count_total_cars + 0.5*(count_total_cars_oo + count_total_cars_dd)

bysort ini_ca hour weekday: egen mean_total_cars_oo = mean(count_total_cars)
bysort end_ca hour weekday: egen mean_total_cars_dd = mean(count_total_cars)
gen flow_car_oo = count_total_cars+ 0.5*(mean_total_cars_oo + mean_total_cars_dd)

gen flow_car = flow_car_od if ini_ca != end_ca
replace flow_car = flow_car_oo if ini_ca == end_ca


bysort ini_ca hour weekday (ind): gen count_total_buses_oo = count_buses[_N]
bysort end_ca hour weekday (ind): gen count_total_buses_dd = count_buses[_N]
gen flow_bus_od = count_buses + 0.25*(count_total_buses_oo + count_total_buses_dd)

bysort ini_ca hour weekday: egen mean_total_buses_oo = mean(count_buses)
bysort end_ca hour weekday: egen mean_total_buses_dd = mean(count_buses)
gen flow_bus_oo = count_buses+ 0.25*(mean_total_buses_oo + mean_total_buses_dd)

gen flow_bus = flow_bus_od if ini_ca != end_ca
replace flow_bus = flow_bus_oo if ini_ca == end_ca

keep count* speed* miles_* mean_* ini_ca end_ca hour weekday time_* flow_* market_size
save "$stem/data/congestion/flows_from_master_july_2025_replication", replace

preserve
gen log_speed = log(miles_bus_google*1609/time_bus_google)
collapse log_speed, by( hour weekday)
gen weekend = 1-weekday
sort weekend hour
gen how = _n 
twoway scatter log_speed how 
restore

/////////////// Construct A_hat for trains /////////////////////////
import delimited "$stem/data/main/marketshares_ca_ca_model_jan2020_WITH_FLOWS_expanded.csv, clear

keep weekend hour tripmiles tripseconds mode dropoffcommunityarea pickupcommunityarea

keep if mode == "train"

rename dropoffcommunityarea end_ca
rename pickupcommunityarea ini_ca

* Drop missing
drop if ini_ca == .
drop if end_ca == .

gen weekday = 1-weekend
drop weekend

* Keep only adjacent community areas
merge m:1 ini_ca end_ca using "ca_to_edge_crosswalk"
keep if _merge == 3
drop _merge

gen distance = tripmiles*1609
rename tripseconds time

* Compute mean distance and time 
bysort edge: egen mean_distance = mean(tripmiles*1609)
bysort edge: egen mean_time = mean(time)

gen a_hat = mean_distance/mean_time
gen a_hat_mean = a_hat
gen speed_hat = a_hat
gen speed = tripmiles*1609/time

* Compute means of factors
bysort edge: egen a_e = mean(a_hat)
bysort hour weekday: egen a_t = mean(a_hat)

gen time_hat = mean_time
gen time_0 = time_hat 

keep ini_ca end_ca edge hour weekday a_hat a_e a_t distance mean_distance time* speed*

save "$stem/data/congestion/train_edge_parameters_july_2025_replication", replace
