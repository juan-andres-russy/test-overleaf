import requests
import sys
import csv
import codecs
import pandas as pd
import os

os.chdir(os.getenv("OPT_TRANS_PATH"))

# API configuration parameters
location_interest = {"lon": -87.632, "lat": 41.884}
units = "metric"
date_range = ["2020-01-01", "2020-01-31"]  # Updated to match the target filename
api_key = "" # From https://www.visualcrossing.com/weather-api/
content_type = "csv"

# Construct the API request URL
base_url = "https://weather.visualcrossing.com/VisualCrossingWebServices/rest/services/timeline"
coordinates = f"{location_interest['lat']}%2C{location_interest['lon']}"
date_string = f"{date_range[0]}/{date_range[1]}"
query_params = f"?unitGroup={units}&include=hours&key={api_key}&contentType={content_type}"

request_url = f"{base_url}/{coordinates}/{date_string}{query_params}"

# Make the API request
response = requests.request("GET", request_url)
if response.status_code != 200:
    print('Unexpected Status code: ', response.status_code)
    sys.exit()

# Parse the CSV response and create a pandas DataFrame
csv_lines = response.text.splitlines()
csv_reader = csv.reader(csv_lines, delimiter=',', quotechar='"')

# Convert CSV to DataFrame
data_rows = list(csv_reader)
headers = data_rows[0]  # First row contains column headers
data = data_rows[1:]    # Remaining rows contain data

df = pd.DataFrame(data, columns=headers)

# Process the DataFrame
# Split the name column into latitude and longitude
df[['latitude', 'longitude']] = df['name'].str.split(',', expand=True)
df['latitude'] = df['latitude'].astype(float)
df['longitude'] = df['longitude'].astype(float)

# Change name values to "Chicago"
df['name'] = 'Chicago'

# Drop unnecessary columns
df = df.drop(columns=['conditions', 'icon', 'stations'])

# Reorder columns to put name, longitude, and latitude first
columns = df.columns.tolist()
# Remove these columns from the list first
columns.remove('name')
columns.remove('longitude')
columns.remove('latitude')
# Add them at the beginning in the specified order
new_column_order = ['name', 'latitude', 'longitude'] + columns
df = df[new_column_order]

# Create the data/raw directory if it doesn't exist
os.makedirs('data/raw', exist_ok=True)

# Save the DataFrame to CSV file
output_path = 'data/raw/weather/hourly - chicago 2020-01-02 to 2020-01-31.csv'
os.makedirs(os.path.dirname(output_path), exist_ok=True)
df.to_csv(output_path, index=False)
