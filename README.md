# Bluegrass Beacon

Mapping overdose, suicide and mental distress across Kentucky's 120 counties.

Live site: https://bluegrassbeacon.org

Project lead and maintainer: Ruth Temitope Abioye, MPH (abioyeruth13@gmail.com)

An R-built, static website mapping the joint risk of drug overdose death, suicide
and frequent mental distress across Kentucky's 120 counties, and flagging counties
where high risk meets thin mental health services. Version 0.3.0 has icon tabs, in
this order: Home, How to use, Map, Charts, Trends, KY vs states, Priority counties,
Compare counties, All counties, Methodology, Data sources and About. The Home page and Trends
tab also load CDC's provisional overdose death counts live in the visitor's browser.

Data: County Health Rankings & Roadmaps 2025 release, updated with the March 2026
supplemental release (overdose deaths 2021-2023, suicides 2019-2023, mental health
providers 2025, uninsurance 2023; frequent mental distress stays at 2022 because the
supplement has no 2023 estimates for Kentucky).

## Files

- `build_ky_risk_map.R`: downloads the data, scores every county, runs the hot-spot
  analysis and writes the web page. Each step is explained in the script.
- `template.html`: the page layout, styles and interactivity. R fills in the data.
- `index.html`: the finished page that the website shows.
- `ky_county_profiles.csv`: every county's measures, scores, ranks and flags.
- `analytic_supplement_20260325.csv`: the March 2026 supplemental release. The script
  uses it for the newer years and keeps the 2025 values to show the change.
- `ruth_photo.jpg`: photo used on the About card.
- `CNAME`: tells GitHub Pages to use the bluegrassbeacon.org address. Do not delete.

## Run it

1. Install R (4.1 or later).
2. Open a terminal in this folder and run `Rscript build_ky_risk_map.R`.
   The first run installs the packages `sf`, `maps`, `spdep` and `jsonlite` if needed.
3. The script writes a new `index.html` and `ky_county_profiles.csv` into a `docs` folder. Open `docs/index.html` to check it.

The script downloads the County Health Rankings & Roadmaps analytic data file. If the
download fails, download "2025 CHR CSV Analytic Data" (`analytic_data2025_v3.csv`) from the Data & Documentation page of countyhealthrankings.org
yourself and put it next to the script. Without the file, the page is built from a
clearly labelled sample dataset.

To use a newer release, change `CHR_YEAR` and `CHR_URL` in Step 2 of the script.

## Update the live site

The site is published with GitHub Pages from the `main` branch, root folder, at https://bluegrassbeacon.org.

1. Run the script (see above).
2. Upload the new `docs/index.html` and `docs/ky_county_profiles.csv` to the top level of this repository
   (Add file > Upload files), replacing the old ones, and commit.
3. The site updates within a few minutes.

## Methods in brief

- Joint risk score: average z-score of overdose deaths, suicides and frequent mental
  distress (at least 2 of the 3 needed).
- Service gap score: average z-score of low mental health provider supply and uninsurance.
- Priority county: top third for both scores.
- Hot spots: Local Moran's I, queen contiguity, p < 0.05.
