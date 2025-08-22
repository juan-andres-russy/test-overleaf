* ------------------------------------------------------------------------------
* Project: Transport Tech
* Purpose: Estimation of congestion production function
* Author: Milena Almagro, Sriram Tolety
* ------------------------------------------------------------------------------
global stem : env OPT_TRANS_PATH
display "$stem"

* Load the dataset before the loop
use "$stem/data/congestion/flows_from_master_july_2025_replication", clear
tempfile flows_data
save `flows_data', replace

* Load the weather data
use "$stem/data/congestion/weather_clean", clear
tempfile weather_data
save `weather_data', replace

* Load the crosswalk data
use "$stem/data/congestion/ca_to_edge_crosswalk", clear
tempfile crosswalk_data
save `crosswalk_data', replace

local limited _limited

* _limited
local speed_type google
* realtime google -> We've decided to use google times

local `mode' car

foreach mode in car bus {
    use `flows_data', clear
    gen mode = "`mode'"

    * Merge weather data
    merge m:1 hour weekday using `weather_data'
    drop _merge

    * rename final variables for estimation
    rename speed_`mode'_`speed_type' speed
    keep if speed != .
    rename miles_`mode'_`speed_type' tripmiles
    rename time_`mode'_`speed_type' tripseconds
    rename mean_tripmiles_`mode'_`speed_type' mean_tripmiles

    keep ini_ca end_ca count_total_cars count_cars count_buses speed *tripmiles weekday hour temp precip snow snowdepth visibility flow* tripseconds market_size mode
	
    * Generate weights
    egen edge = group(ini_ca end_ca)
    bysort edge: egen weight = sum(count_cars)
    display "Adjusting weights"
	replace weight = 5*weight if weekday == 1
	replace weight = 2*weight if weekday == 0

    * Weight for buses
    local w_bus = 2 
    * Define total flow
    gen vehicle_flow_`mode' = flow_car + `w_bus'*flow_bus

    * Define log variables  
    gen log_time_`mode' = log(tripseconds)
    gen log_flow_`mode' = log(vehicle_flow_`mode')
    label var log_flow_`mode' "Log Flow"
    gen log_market_size_`mode' = log(market_size)
    gen log_speed_`mode' = log(speed)
	gen log_flow = log_flow_`mode'

    * Define minimum
    bysort edge: egen min_time_`mode' = min(tripseconds)

    * Define free flow time
    if ("`limited'" == "_limited" & "`mode'" == "bus"){
		
		* Compute average speed at night 
        gen night_`mode' = (hour>= 22)&(hour != .)|(hour == 0)
		bysort edge: egen mean_tripseconds = mean(tripseconds)
		bysort edge night_`mode': egen mean_tripseconds_night = mean(tripseconds)
		bysort edge (night_`mode'): replace mean_tripseconds_night = mean_tripseconds_night[_N]
		
		* Count how many observations are above the mean night time 
		gen ind = (tripseconds >=  mean_tripseconds_night)
		bysort edge: egen above_threshold = sum(ind)
		
		* Compute average time below the mean log flow 
		bysort edge: egen mean_log_flow = mean(log_flow)
		gen ind_low_flow = log_flow < mean_log_flow
		bysort edge ind_low_flow: egen mean_time_flow_category = mean(tripseconds)
		bysort edge (ind_low_flow): gen mean_time_low_flow = mean_time_flow_category[_N]
		
		* If observations above the mean night speed >= 30 => freeflow time = mean night time
		* Otherwise assign time during low flow hours 
        gen time_freeflow_`mode' = mean_time_low_flow
		replace time_freeflow_`mode' = mean_tripseconds_night if above_threshold >= 30
        replace time_freeflow_`mode' = min_time_`mode' if time_freeflow_`mode' == .
    }
    else{
        gen night_`mode' = (hour <= 5)
        bysort edge night_`mode': egen time_freeflow_`mode' = mean(tripseconds)
        bysort edge (night_`mode'): replace time_freeflow_`mode' = time_freeflow_`mode'[_N]
        replace time_freeflow_`mode' = min_time_`mode' if time_freeflow_`mode' == .
    }
    drop night_`mode'	

    * Congestion restriction
    gen no_congestion_`mode' = (tripseconds<=(1+0.1)*time_freeflow_`mode')
    *gen time_0_`mode' = time_freeflow_`mode'
	 gen time_0 = time_freeflow_`mode'
	 

    * Generate dummy variables
    tab hour, gen(dummies_h_`mode')

    * Generate peak-hour dummy
    gen morning_peak_`mode' = (hour >= 7 & hour <= 10)*(weekday == 1)
    gen afternoon_peak_`mode' = (hour >= 15 & hour <= 19)*(weekday == 1)
    gen peak_`mode' = morning_peak_`mode' + afternoon_peak_`mode'
    gen night_`mode' = (hour >= 22 & hour <= 5)
    gen day_`mode' = (hour >= 6)
    gen int_log_market_size_`mode' = log_market_size_`mode'*peak_`mode'
    gen int_market_size_`mode' = market_size*peak_`mode'
    gen int_hour_weekday_`mode' = group(hour )
    bysort hour weekday: egen total_market_size_`mode' = sum(market_size)
    gen int_market_size_distance_`mode' = market_size*tripmiles
    bysort hour weekday: egen int_total_market_size_`mode' = sum(int_market_size_distance_`mode')

    label var log_time_`mode' "Log Time"
    label var log_speed_`mode' "Log Speed"

    gen bus_subset_`mode' = (mode == "bus")*(hour < 6)*("`limited'" == "_limited")

    eststo reg1_`mode': reghdfe log_time_`mode' log_flow [aweight = weight] if no_congestion_`mode' == 0 & flow_car > 0 & bus_subset_`mode' == 0, absorb(edge) vce(robust)
    estadd local fe "\checkmark", replace
    estadd local con "\xmark", replace 
    estadd local IV "\xmark", replace
    estadd scalar r2within `e(r2_within)', replace
    eststo reg2_`mode': reghdfe log_time_`mode' log_flow temp precip snow snowdepth visibility [aweight = weight] if no_congestion_`mode' == 0 & flow_car > 0 & bus_subset_`mode' == 0, absorb(edge) vce(robust)
    estadd local fe "\checkmark", replace
    estadd local con "\checkmark", replace
    estadd local IV "\xmark", replace
    estadd scalar r2within `e(r2_within)', replace
    eststo reg3_`mode': ivreghdfe log_time_`mode' (log_flow = total_market_size_`mode') temp precip snow snowdepth visibility [aweight = weight] if no_congestion_`mode' == 0 & flow_car > 0 & bus_subset_`mode' == 0, absorb(edge) robust
    estadd local fe "\checkmark", replace
    estadd local con "\checkmark", replace
    estadd local IV "\checkmark", replace 
    estadd scalar r2within `e(r2)', replace 
	
	///////////////// Export for simulation ///////////////////////////
	egen gg = group(hour weekday)
	xtset edge gg
	eststo reg_final: xtivreg2 log_speed (log_flow = total_market_size) temp precip snow snowdepth visibility [aweight = weight] if no_congestion == 0 & flow_car > 0 & bus_subset_`mode' == 0, fe robust
	predict res, e
	gen log_speed_hat = log_speed_`mode'-res
	twoway scatter log_speed_`mode' log_speed_hat || lfit  log_speed_`mode' log_speed_hat
	twoway scatter log_speed_`mode' log_flow if ini_ca ==3 & end_ca == 6 || scatter  log_speed_`mode' log_flow if no_congestion_`mode' ==1 & ini_ca ==3 & end_ca == 6, mcolor(red)

	drop log_speed_hat

	esttab reg_final using "~/Dropbox/chicago_tnc_data/output/model_parameters/congestion/`mode'_congestion_elasticities`limited'_concatenated_july_2025_replication.csv", replace keep(log_flow) not nostar se noobs plain wide nomtitles coeflabels(log_flow "`mode'")

	gen a_t = 0
	foreach var in temp precip snow snowdepth visibility  {
		replace a_t = a_t + _b[`var']*`var'	
	}
	gen a_e = log_speed-a_t-res-_b[log_flow]*log_flow
	gen a_hat = a_e + a_t 
	gen speed_hat = exp(log_speed-res)
	gen distance = tripmiles*1609
	gen mean_distance = mean_tripmiles*1609
	gen time_hat = mean_distance/speed_hat
	replace speed_hat = mean_distance/time_0 if no_congestion == 1
	replace time_hat = time_0 if no_congestion == 1
	gen time = tripsecond

	rename vehicle_flow flow

	* Export a coefficients in levels
	replace a_hat = exp(a_hat)
	replace a_e = exp(a_e)
	replace a_t = exp(a_t)

	keep hour weekday ini_ca end_ca a_hat a_e a_t flow distance mean_distance time time_hat time_0 speed_hat speed flow_car flow_bus flow mode

	sum time*

	merge m:1 ini_ca end_ca using `crosswalk_data'
	keep if _merge == 3
	drop _merge 

	save "$stem/data/congestion/`mode'_edge_parameters`limited'_july_2025_replication", replace 
	
}

* Create LaTeX table and export to .tex file
esttab reg1_bus reg2_bus reg3_bus ///
       reg1_car reg2_car reg3_car using "output/congestion/congestion_estimation_combined_july_2025_replication.tex", ///
    s(fe con IV r2within widstat N, fmt(0 0 0 3 3 0) label("Edge FE" "Weather controls" "IV" "within \$R^{2}$" "First-stage F" "Observations" )) ///
    mlabels("FE" "+ Weather" "+ IV" "FE" "+ Weather" "+ IV") ///
    mgroups("Bus" "Car", pattern(1 0 0 1 0 0) prefix(\multicolumn{@span}{c}{) suffix(}) span erepeat(\cmidrule(lr){@span})) ///
    b(3) se(3) star(* 0.10 ** 0.05 *** 0.01) ///
	varwidth(10) ///
    title(Dep. Var.: Log travel time in traffic \label{tab:congestion_estimation_results_combined}) ///
    booktabs varlabels(log_flow "Log Flow") ///
	label drop(_cons temp precip snow snowdepth visibility) ///
    substitute(\_ _) ///
	replace
