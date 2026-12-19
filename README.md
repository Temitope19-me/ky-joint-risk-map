# KY Joint Risk Map

An R-built, static web page mapping the joint risk of drug overdose death, suicide
and frequent mental distress across Kentucky's 120 counties, and flagging counties
where high risk meets thin mental health services.

## Files

- `build_ky_risk_map.R`: downloads the data, scores every county, runs the hot-spot
  analysis and writes the web page. Each step is explained in the script.
- `template.html`: the page layout, styles and interactivity. R fills in the data.
- `docs/index.html`: the finished page (open it in any browser).
- `docs/ky_county_profiles.csv`: every county's measures, scores, ranks and flags.

## Run it

1. Install R (4.1 or later).
2. Open a terminal in this folder and run `Rscript build_ky_risk_map.R`.
   The first run installs the packages `sf`, `maps`, `spdep` and `jsonlite` if needed.
3. Open `docs/index.html`.

The script downloads the County Health Rankings & Roadmaps analytic data file. If the
download fails, download "2025 CHR CSV Analytic Data" (`analytic_data2025_v3.csv`) from the Data & Documentation page of countyhealthrankings.org
yourself and put it next to the script. Without the file, the page is built from a
clearly labelled sample dataset.

To use a newer release, change `CHR_YEAR` and `CHR_URL` in Step 2 of the script.

## Publish it free on GitHub Pages

1. Create a public GitHub repository and upload this folder's contents
   (keep the `docs` folder as it is).
2. In the repository, go to Settings > Pages. Under "Build and deployment" choose
   "Deploy from a branch", branch `main`, folder `/docs`, then Save.
3. The site appears at `https://<username>.github.io/<repository>/` within a few minutes.

Re-run the script and upload the new `docs/` folder whenever the data are updated.

## Methods in brief

- Joint risk score: average z-score of overdose deaths, suicides and frequent mental
  distress (at least 2 of the 3 needed).
- Service gap score: average z-score of low mental health provider supply and uninsurance.
- Priority county: top third for both scores.
- Hot spots: Local Moran's I, queen contiguity, p < 0.05.
