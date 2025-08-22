* ------------------------------------------------------------------------------
* Project: Transport Tech
* Purpose: Estimate missing A_hat in congestion function estimation
* Author: Milena Almagro
* ------------------------------------------------------------------------------

global stem : env OPT_TRANS_PATH
display "$stem"

local limited _limited
* _limited

* Create congestion elasticity results
import delimited "$stem/data/congestion/car_congestion_elasticities`limited'_july_2025_replication.csv", clear
rename v1 mode
rename b beta
gen weight = 1
save "$stem/data/congestion/car_congestion_elasticities`limited'_july_2025_replication", replace
import delimited "$stem/data/congestion/bus_congestion_elasticities`limited'_july_2025_replication", clear
rename v1 mode
rename b beta
gen weight = 2
save "$stem/data/congestion/bus_congestion_elasticities`limited'_july_2025_replication", replace
append using "$stem/data/congestion/car_congestion_elasticities`limited'_july_2025_replication.csv"
insobs 1
replace mode = "train" if mode == ""
replace weight = 0 if weight == .
replace beta = 0 if beta == .
replace se = 0 if se == .
export delimited "$stem/data/congestion/elasticities_free_flow`limited'_no_bus_early_morning_july_2025_replication", replace 
save "$stem/data/congestion/elasticities_free_flow`limited'_no_bus_early_morning_july_2025_replication", replace
export delimited "$stem/data/congestion/elasticities_free_flow`limited'_no_bus_early_morning_july_2025_replication", replace 


* Import and append
local limited _limited
* _limite
use "$stem/data/main/train_edge_parameters_july_2025_replication", clear
gen mode = "train"

append using "$stem/data/main/bus_edge_parameters`limited'_july_2025_replication"
append using "$stem/data/main/car_edge_parameters`limited'_july_2025_replication"

gen missing = 1

* Mode identifier
gen mode_id = 1 if mode == "car"
replace mode_id = 2 if mode == "bus"
replace mode_id = 3 if mode == "train"

* Complete panel
egen gg = group(hour weekday mode_id)
xtset edge gg 
tsfill, full
drop mode_id

* Fill identifiers
bysort gg (hour): replace hour = hour[1] if hour == .
bysort gg (weekday): replace weekday = weekday[1] if weekday == .
bysort edge (ini_ca): replace ini_ca = ini_ca[1] if ini_ca == .
bysort edge (end_ca): replace end_ca = end_ca[1] if end_ca == .
bysort gg (mode): replace mode = mode[_N] if mode == ""

replace missing = 0 if missing == .

* Fill mean_distance, time_0 to be constant by edge 
bysort edge mode (mean_distance): replace mean_distance = mean_distance[1] if mean_distance == .
replace mean_distance = 200 if mean_distance == .
bysort edge mode (time_0): replace time_0 = time_0[1] if time_0 == .

* Impute distance with mean_distance by edge if missing
replace distance = mean_distance if distance == . &  mode != "train"
replace distance = 200 if distance == . &  mode != "train"

* Fill missing for bus and car with mean within edge 
bysort edge mode: egen  mean_time_hat = mean(time_hat)
replace time_hat = mean_time_hat if time_hat == . &  mode != "train"
bysort edge mode: egen  mean_time = mean(time)
replace time = mean_time if time == . &  mode != "train"
bysort edge mode: egen  mean_speed = mean(speed)
replace speed = mean_speed if speed == . &  mode != "train"
bysort edge mode: egen  mean_speed_hat = mean(speed_hat)
replace speed_hat = mean_speed_hat if speed_hat == . &  mode != "train"


* Fill A_hat for those with info on a_e (these correspond to edges not observed for some time periods) 
bysort edge mode (a_e): replace a_e = a_e[1] if a_e == . & mode != "train"
egen how = group(hour weekday)
bysort how mode (a_t): replace a_t = a_t[1] if a_t == . & mode != "train"
replace a_hat = a_e * a_t if a_hat == . & mode != "train"

* Fill A_hat for those without info on a_e (these correspond to mode X edges never observed ) 
bysort ini_ca mode hour weekday: egen mean_a_e_ini_ca = mean(a_e) 
bysort ini_ca (end_ca hour weekday mode): gen new_end_ca = (end_ca[_n-1]!= end_ca)
bysort ini_ca (end_ca hour weekday mode): egen total_end = sum(new_end_ca)
replace total_end = total_end-1

bysort end_ca mode hour weekday: egen mean_a_e_end_ca = mean(a_e) 
bysort end_ca (ini_ca hour weekday mode): gen new_ini_ca = (ini_ca[_n-1]!= ini_ca)
bysort end_ca (ini_ca hour weekday mode): egen total_ini = sum(new_ini_ca)
replace total_ini = total_ini-1

replace a_e = (total_ini*mean_a_e_ini + total_end*mean_a_e_end)/(total_ini + total_end) if a_e == . & mode != "train"
replace a_hat = a_e * a_t if a_hat == . & mode != "train"

* Replace a_hat, time_0, etc for edges that do not have any observation
bysort mode: egen mean_city_speed = mean(speed) 
replace a_hat = mean_city_speed if a_hat == . & mode != "train"
replace speed = mean_city_speed if speed == . & mode != "train"
bysort mode: egen mean_city_speed_hat = mean(speed_hat) 
replace speed_hat = mean_city_speed_hat if speed_hat == . & mode != "train"
bysort mode: egen mean_time_0 = mean(time_0) 
replace time_0 = mean_time_0 if time_0 == . & mode != "train"
bysort mode: egen mean_time_city = mean(time) 
replace time = mean_time_city if time == . & mode != "train"
bysort mode: egen mean_time_hat_city = mean(time_hat) 
replace time_hat = mean_time_hat_city if time_hat == . & mode != "train"




* Trains: Replace a_hat, time_hat, time_0, speed, speed_hat 
bysort edge mode (a_hat): replace a_hat = a_hat[1] if a_hat == . & mode == "train"
bysort edge mode (time_hat): replace time_hat = time_hat[1] if time_hat == . & mode == "train"
bysort edge mode (speed_hat): replace speed_hat = speed_hat[1] if speed_hat == . & mode == "train"
bysort edge mode (time_0): replace time_0 = time_0[1] if time_0 == . & mode == "train"

* Trains: Replace speed with mean speed for edges that are missing 
bysort edge mode: replace speed = mean_city_speed if speed == . & mode == "train"
bysort edge mode: replace speed_hat = mean_city_speed if speed_hat == . & mode == "train"

* Trains: Replace distance with 1.25 car distance for edges that are missing 
bysort edge: egen _mean_distance_car = mean(distance) if mode == "car"
bysort edge: egen mean_distance_car = max(_mean_distance_car)
replace mean_distance = 1.25*mean_distance_car if mode == "train" & mean_distance == . 
replace distance = 1.25*mean_distance_car if distance == . & mode == "train"

* Trains: Replace a_hat for edges that do not have any observation
replace a_hat = mean_city_speed if a_hat == . & mode == "train"

* Trains: Replace time for edges that are missing 
replace time_hat = mean_distance/speed_hat if time_hat == . & mode == "train"
replace time_0 = mean_distance/speed_hat if time_0 == . & mode == "train"
replace time = mean_distance/speed_hat if time == . & mode == "train"

* Compute a_hat_mean 
bysort edge mode: egen a_hat_mean = mean(a_hat)

* Fill flows  
replace flow = 0 if flow == .
replace flow_car = 0 if flow_car == .
replace flow_bus = 0 if flow_bus == .

keep mode ini_ca end_ca hour weekday a_hat* distance speed* time* flow* mean_distance

* Compute factor
merge m:1 mode using elasticities_free_flow
drop _merge
gen a_hat_gap = max((time_0/mean_distance) * a_hat * flow^beta,1)
replace a_hat_gap = 1 if mode == "train"

* Drop unnecessary variables 
drop beta weight


sort ini_ca end_ca hour weekday mode
order ini_ca end_ca hour weekday mode a_hat* time* flow*

bysort mode: sum time*

export delimited "$stem/data/main/edge_parameters_with_a_hat_imputation_free_flow`limited'_no_bus_early_morning_july_2025_replication", replace
