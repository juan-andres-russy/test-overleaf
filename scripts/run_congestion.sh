#!/bin/bash
cd $OPT_TRANS_PATH
stata-se scripts/congestion/0_clean_master_data.do
stata-se scripts/congestion/2_estimation_calibrated_model_combined.do
stata-se scripts/congestion/3_fill_missing_a_hat.do
