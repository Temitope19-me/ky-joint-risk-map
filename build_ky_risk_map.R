# Bluegrass Beacon (formerly the Kentucky Joint Risk Map)
# Builds a self-contained web page (index.html) mapping the joint risk of
# mental distress, suicide and drug overdose across Kentucky's 120 counties,
# and flags counties where high risk meets thin mental health services.
#
# Run with:  Rscript build_ky_risk_map.R
# Output:    docs/index.html   (open in any browser, or publish on GitHub Pages)
#            docs/ky_county_profiles.csv
#
# Data: County Health Rankings & Roadmaps analytic data file (downloaded
# automatically). If the download fails, or USE_SAMPLE is TRUE, the script
# uses a clearly labelled sample dataset so you can see how the page works.

# Step 1: Load packages (sf for county shapes, maps for the bundled county
#         boundaries, spdep for spatial cluster analysis, jsonlite for the page)
pkgs <- c("sf", "maps", "spdep", "jsonlite")
missing <- pkgs[!vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing) > 0) install.packages(missing, repos = "https://cloud.r-project.org")
suppressPackageStartupMessages({ library(sf); library(spdep); library(jsonlite) })
sf_use_s2(FALSE)

# Step 2: Settings you may want to change
USE_SAMPLE  <- FALSE
CHR_YEAR    <- 2025
CHR_URL     <- "https://www.countyhealthrankings.org/sites/default/files/media/document/analytic_data2025_v3.csv"
CHR_FILE    <- basename(CHR_URL)
OUT_DIR     <- "docs"
APP_VERSION <- "0.3.0"
SUPP_FILE   <- "analytic_supplement_20260325.csv"  # CHR&R March 2026 supplemental release (optional)
AUTHOR_NAME  <- "Ruth Temitope Abioye, MPH"
AUTHOR_ROLE  <- "Project lead and maintainer"
AUTHOR_TITLE <- "Public Health Researcher (Behavioral Health and Substance Use) | MPH (Distinction), University of Dundee | Commonwealth Shared Scholar"
AUTHOR_EMAIL <- "abioyeruth13@gmail.com"
AUTHOR_PHOTO <- "ruth_photo.jpg"
dir.create(OUT_DIR, showWarnings = FALSE)
set.seed(2026)

# Step 3: List Kentucky's 54 Appalachian counties (Appalachian Regional Commission)
appalachian <- c("Adair", "Bath", "Bell", "Boyd", "Breathitt", "Carter", "Casey", "Clark",
  "Clay", "Clinton", "Cumberland", "Edmonson", "Elliott", "Estill", "Fleming", "Floyd",
  "Garrard", "Green", "Greenup", "Harlan", "Hart", "Jackson", "Johnson", "Knott", "Knox",
  "Laurel", "Lawrence", "Lee", "Leslie", "Letcher", "Lewis", "Lincoln", "McCreary",
  "Madison", "Magoffin", "Martin", "Menifee", "Metcalfe", "Monroe", "Montgomery", "Morgan",
  "Nicholas", "Owsley", "Perry", "Pike", "Powell", "Pulaski", "Robertson", "Rockcastle",
  "Rowan", "Russell", "Wayne", "Whitley", "Wolfe")
stopifnot(length(appalachian) == 54)

# Step 4: Build Kentucky county shapes from the maps package (no download needed),
#         attach 5-digit FIPS codes and project to the Kentucky state plane (EPSG:3089)
ky <- st_as_sf(maps::map("county", "kentucky", plot = FALSE, fill = TRUE))
data(county.fips, package = "maps")
ky$fips <- sprintf("%05d", county.fips$fips[match(ky$ID, county.fips$polyname)])
ky$county <- tools::toTitleCase(sub("^kentucky,", "", ky$ID))
ky$county[ky$county == "Mccreary"] <- "McCreary"
ky$county[ky$county == "Mccracken"] <- "McCracken"
ky$county[ky$county == "Larue"] <- "LaRue"
ky$county[ky$county == "Mclean"] <- "McLean"
ky <- st_make_valid(ky)
ky <- st_transform(ky, 3089)
ky <- ky[order(ky$fips), c("fips", "county")]
ky$appalachian <- ky$county %in% appalachian
stopifnot(nrow(ky) == 120, sum(ky$appalachian) == 54)

# Step 5: Get the county data. Try the County Health Rankings file; if that fails,
#         fall back to the sample dataset
read_chr <- function() {
  if (!file.exists(CHR_FILE) || file.size(CHR_FILE) < 1e5) {
    tmp <- tempfile(fileext = ".csv")
    ok <- tryCatch(download.file(CHR_URL, tmp, mode = "wb", quiet = TRUE) == 0, error = function(e) FALSE)
    if (!ok || file.size(tmp) < 1e5) stop("download failed; you can download the file yourself from ",
                                          CHR_URL, " and save it next to this script")
    file.copy(tmp, CHR_FILE, overwrite = TRUE)
  }
  hdr   <- read.csv(CHR_FILE, nrows = 1, header = FALSE, check.names = FALSE)
  codes <- read.csv(CHR_FILE, skip = 1, nrows = 1, header = FALSE)
  d     <- read.csv(CHR_FILE, skip = 2, header = FALSE, colClasses = "character")
  names(d) <- as.character(hdr[1, ])
  find <- function(name_pattern, code) {
    j <- which(grepl(name_pattern, names(d), ignore.case = TRUE) & grepl("raw value$", names(d), ignore.case = TRUE))
    if (length(j) == 0) j <- which(tolower(as.character(codes[1, ])) == paste0(code, "_rawvalue"))
    if (length(j) == 0) stop("Column not found in the County Health Rankings file: ", name_pattern)
    as.numeric(d[[j[1]]])
  }
  state <- d[[grep("^State Abbreviation$", names(d))[1]]]
  cfips <- d[[grep("^5-digit FIPS Code$", names(d))[1]]]
  keep  <- state == "KY" & !grepl("000$", cfips)
  data.frame(
    fips          = sprintf("%05d", as.integer(cfips[keep])),
    overdose      = find("^Drug Overdose Deaths raw", "v138")[keep],
    suicide       = find("^Suicides raw", "v161")[keep],
    distress      = find("^Frequent Mental Distress raw", "v145")[keep],
    mh_providers  = find("^Mental Health Providers raw", "v062")[keep],
    uninsured     = find("^Uninsured raw", "v085")[keep],
    income        = find("^Median Household Income raw", "v063")[keep],
    rural         = find("^% Rural raw", "v058")[keep],
    population    = find("^Population raw", "v051")[keep])
}

make_sample <- function() {
  a <- ky$appalachian; n <- nrow(ky)
  pop <- round(exp(rnorm(n, ifelse(a, 9.9, 10.3), 0.8)))
  pop[ky$county == "Jefferson"] <- 780000; pop[ky$county == "Fayette"] <- 320000
  d <- data.frame(
    fips         = ky$fips,
    overdose     = pmax(round(rnorm(n, 38 + 28 * a, 12), 1), 5),
    suicide      = pmax(round(rnorm(n, 17 + 6 * a, 4), 1), 4),
    distress     = round(pmin(pmax(rnorm(n, 0.165 + 0.045 * a, 0.015), 0.10), 0.30), 3),
    mh_providers = round(exp(rnorm(n, log(ifelse(a, 1.1e-3, 1.9e-3)), 0.55)), 6),
    uninsured    = round(pmin(pmax(rnorm(n, 0.065 + 0.01 * a, 0.012), 0.03), 0.14), 3),
    income       = round(rnorm(n, 58000 - 17000 * a, 7000), -2),
    rural        = round(pmin(pmax(rnorm(n, 0.62 + 0.25 * a, 0.18), 0), 1), 3),
    population   = pop)
  d$overdose[d$population < 8000 & runif(n) < 0.6] <- NA
  d$suicide[d$population < 10000 & runif(n) < 0.7] <- NA
  d
}

is_sample <- USE_SAMPLE
dat <- NULL
if (!USE_SAMPLE) {
  dat <- tryCatch(read_chr(), error = function(e) {
    message("Could not use the County Health Rankings file (", conditionMessage(e), ").")
    message("Falling back to the SAMPLE dataset. The page will be labelled as sample data.")
    NULL
  })
  if (is.null(dat)) is_sample <- TRUE
}
if (is_sample) dat <- make_sample()
DATA_LABEL <- if (is_sample) "Sample data (fictional values for demonstration only)" else
  sprintf("County Health Rankings & Roadmaps, %d release", CHR_YEAR)

# Step 6: Put every measure on a common scale (rates per 100,000 and percentages)
to_pct  <- function(x) if (max(x, na.rm = TRUE) <= 1) 100 * x else x
to_rate <- function(x) if (max(x, na.rm = TRUE) < 1) 1e5 * x else x
dat <- within(dat, {
  distress <- to_pct(distress); uninsured <- to_pct(uninsured); rural <- to_pct(rural)
  mh_providers <- to_rate(mh_providers)
})
ky <- merge(ky, dat, by = "fips", all.x = TRUE)

# Step 6b: Add 95% confidence intervals, death counts and the Kentucky and U.S. benchmarks
#          (used in county profiles and comparisons; skipped for sample data)
YEARS <- list(overdose = "2020-2022", suicide = "2018-2022", distress = "2022", mh = "2024",
              uninsured = "2022", income = "2023", rural = "2020", pop = "2023")
read_extras <- function() {
  codes <- as.character(read.csv(CHR_FILE, skip = 1, nrows = 1, header = FALSE)[1, ])
  d <- read.csv(CHR_FILE, skip = 2, header = FALSE, colClasses = "character")
  names(d) <- codes
  num <- function(v) suppressWarnings(as.numeric(v))
  scale <- c(v138 = 1, v161 = 1, v145 = 100, v062 = 1e5, v085 = 100, v063 = 1)
  key   <- c(v138 = "overdose", v161 = "suicide", v145 = "distress", v062 = "mh", v085 = "uninsured", v063 = "income")
  bench <- function(f) { row <- d[d$fipscode == f, ]; setNames(lapply(names(key), function(k)
    round(num(row[[paste0(k, "_rawvalue")]]) * scale[[k]], 1)), key) }
  kyc <- d[d$state == "KY" & !grepl("000$", d$fipscode), ]
  ext <- lapply(seq_len(nrow(kyc)), function(i) {
    g <- function(k, s) round(num(kyc[[paste0(k, "_", s)]][i]) * scale[[k]], 1)
    list(fips = kyc$fipscode[i],
         overdose = list(lo = g("v138", "cilow"), hi = g("v138", "cihigh"), n = num(kyc$v138_numerator[i])),
         suicide  = list(lo = g("v161", "cilow"), hi = g("v161", "cihigh"), n = num(kyc$v161_numerator[i])),
         distress = list(lo = g("v145", "cilow"), hi = g("v145", "cihigh")))
  })
  st <- d[grepl("000$", d$fipscode) & d$fipscode != "00000", ]
  states <- lapply(seq_len(nrow(st)), function(i) {
    g <- function(k) round(num(st[[paste0(k, "_rawvalue")]][i]) * scale[[k]], 1)
    list(abbr = st$state[i], name = st$county[i], overdose = g("v138"), suicide = g("v161"),
         distress = g("v145"), mh = g("v062"), uninsured = g("v085"), income = g("v063"))
  })
  list(ky = bench("21000"), us = bench("00000"), ext = setNames(ext, kyc$fipscode), states = states)
}
EXTRAS <- if (is_sample) NULL else tryCatch(read_extras(), error = function(e) NULL)

# Step 6c: Update to the March 2026 supplemental release where it has newer data.
#          Overdose deaths 2021-2023, suicides 2019-2023, providers 2025, uninsured 2023.
#          Kentucky has no 2023 frequent mental distress estimates in the supplement, so 2022 is kept.
#          The 2025-release values are kept as "previous" so the page can show the change.
PREV <- NULL; PREV_BENCH <- NULL; SUPP_USED <- FALSE
if (!is_sample && file.exists(SUPP_FILE)) {
  s <- read.csv(SUPP_FILE, header = TRUE, colClasses = "character", check.names = FALSE)
  num <- function(v) suppressWarnings(as.numeric(v))
  upd <- c(overdose = "v138", suicide = "v161", mh = "v062", uninsured = "v085")
  scl <- c(v138 = 1, v161 = 1, v062 = 1e5, v085 = 100)
  col <- c(overdose = "overdose", suicide = "suicide", mh = "mh_providers", uninsured = "uninsured")
  m <- match(ky$fips, s$fipscode)
  PREV_BENCH <- if (is.null(EXTRAS)) NULL else lapply(list(ky = EXTRAS$ky, us = EXTRAS$us), function(x) x[c("overdose", "suicide", "mh", "uninsured")])
  PREV <- data.frame(fips = ky$fips, overdose = ky$overdose, suicide = ky$suicide, mh = ky$mh_providers, uninsured = ky$uninsured)
  for (k in names(upd)) {
    code <- upd[[k]]
    ky[[col[[k]]]] <- round(num(s[[paste0(code, "_rawvalue")]][m]) * scl[[code]], 3)
    if (!is.null(EXTRAS) && k %in% c("overdose", "suicide")) for (i in seq_along(ky$fips)) {
      f <- ky$fips[i]; j <- m[i]
      EXTRAS$ext[[f]][[k]] <- list(lo = round(num(s[[paste0(code, "_cilow")]][j]) * scl[[code]], 1),
                                   hi = round(num(s[[paste0(code, "_cihigh")]][j]) * scl[[code]], 1),
                                   n = num(s[[paste0(code, "_numerator")]][j]))
    }
    if (!is.null(EXTRAS)) {
      for (g in c("ky", "us")) { f <- if (g == "ky") "21000" else "00000"
        EXTRAS[[g]][[k]] <- round(num(s[[paste0(code, "_rawvalue")]][s$fipscode == f]) * scl[[code]], 1) }
      for (i in seq_along(EXTRAS$states)) { a <- EXTRAS$states[[i]]$abbr
        v <- num(s[[paste0(code, "_rawvalue")]][s$state == a & grepl("000$", s$fipscode)])
        if (length(v) == 1) EXTRAS$states[[i]][[k]] <- round(v * scl[[code]], 1) }
    }
  }
  YEARS$overdose <- "2021-2023"; YEARS$suicide <- "2019-2023"; YEARS$mh <- "2025"; YEARS$uninsured <- "2023"
  PREV_YEARS <- list(overdose = "2020-2022", suicide = "2018-2022", mh = "2024", uninsured = "2022")
  DATA_LABEL <- sprintf("County Health Rankings & Roadmaps, %d release with the March 2026 supplemental update", CHR_YEAR)
  SUPP_USED <- TRUE
}

# Step 7: Joint risk score = average of the z-scores for overdose deaths, suicide
#         and frequent mental distress (needs at least 2 of the 3 measures).
#         Service gap score = average z-score of low provider supply and uninsurance
z <- function(x) (x - mean(x, na.rm = TRUE)) / sd(x, na.rm = TRUE)
risk_z <- cbind(z(ky$overdose), z(ky$suicide), z(ky$distress))
n_ok   <- rowSums(!is.na(risk_z))
ky$risk_score <- ifelse(n_ok >= 2, round(rowMeans(risk_z, na.rm = TRUE), 2) + 0, NA)
ky$risk_measures_used <- n_ok
ky$service_gap <- round(rowMeans(cbind(-z(log(ky$mh_providers)), z(ky$uninsured)), na.rm = TRUE), 2) + 0
ky$risk_rank <- rank(-ky$risk_score, na.last = "keep", ties.method = "min")

tert <- function(x) cut(x, quantile(x, c(0, 1/3, 2/3, 1), na.rm = TRUE),
                        labels = c("Low", "Medium", "High"), include.lowest = TRUE)
ky$risk_level    <- as.character(tert(ky$risk_score))
ky$service_level <- as.character(tert(ky$service_gap))
ky$priority <- !is.na(ky$risk_level) & ky$risk_level == "High" & ky$service_level == "High"

# Step 8: Spatial cluster analysis (Local Moran's I, queen contiguity):
#         finds hot spots, where high-risk counties sit next to other high-risk counties
ok  <- !is.na(ky$risk_score)
nb  <- poly2nb(ky[ok, ], queen = TRUE, snap = 500)
lw  <- nb2listw(nb, style = "W", zero.policy = TRUE)
lm  <- localmoran(ky$risk_score[ok], lw, zero.policy = TRUE)
x   <- ky$risk_score[ok]; lag <- lag.listw(lw, x, zero.policy = TRUE)
p   <- lm[, grep("^Pr", colnames(lm))[1]]
cl  <- ifelse(p >= 0.05, "Not significant",
       ifelse(x > 0 & lag > 0, "Hot spot (high-high)",
       ifelse(x < 0 & lag < 0, "Cold spot (low-low)",
       ifelse(x > 0, "High outlier (high-low)", "Low outlier (low-high)"))))
ky$cluster <- "Insufficient data"; ky$cluster[ok] <- cl
gm <- moran.test(x, lw, zero.policy = TRUE)
global_I <- sprintf("Global Moran's I = %.2f (p %s)", gm$estimate[1],
                    ifelse(gm$p.value < 0.001, "< 0.001", sprintf("= %.3f", gm$p.value)))

cat("Data:", DATA_LABEL, "\n")
cat("Counties with a risk score:", sum(ok), "of 120\n")
cat("Priority counties (high risk + high service gap):", sum(ky$priority), "\n")
cat("Hot spots:", sum(ky$cluster == "Hot spot (high-high)"), "|", global_I, "\n")

# Step 9: Save the county profiles as a CSV (for analysts and for the page's download button)
prof <- st_drop_geometry(ky)[, c("fips", "county", "appalachian", "population", "overdose",
  "suicide", "distress", "mh_providers", "uninsured", "income", "rural", "risk_score",
  "risk_rank", "risk_level", "service_gap", "service_level", "priority", "cluster")]
num1 <- c("overdose", "suicide", "distress", "mh_providers", "uninsured", "rural")
prof[num1] <- lapply(prof[num1], round, 1)
prof <- prof[order(prof$risk_rank), ]
write.csv(prof, file.path(OUT_DIR, "ky_county_profiles.csv"), row.names = FALSE, na = "")

# Step 10: Convert the county shapes into SVG paths for the web page
geo <- st_simplify(ky, dTolerance = 300, preserveTopology = TRUE)
bb  <- st_bbox(geo); W <- 1000
sc  <- W / (bb["xmax"] - bb["xmin"]); H <- ceiling((bb["ymax"] - bb["ymin"]) * sc)
to_path <- function(g) {
  polys <- if (inherits(g, "MULTIPOLYGON")) unlist(g, recursive = FALSE) else g
  paste(vapply(polys, function(ring) {
    xy <- ring
    px <- round((xy[, 1] - bb["xmin"]) * sc, 1); py <- round((bb["ymax"] - xy[, 2]) * sc, 1)
    paste0("M", paste(px, py, sep = ",", collapse = "L"), "Z")
  }, character(1)), collapse = "")
}
paths <- vapply(st_geometry(geo), function(g) to_path(st_cast(g, "MULTIPOLYGON")), character(1))
centroids <- st_coordinates(st_point_on_surface(st_geometry(geo)))

# Step 11: Package the data (and the project lead's details and photo) for the page as JSON
recs <- lapply(seq_len(nrow(ky)), function(i) {
  r <- st_drop_geometry(ky)[i, ]
  list(fips = r$fips, name = r$county, app = r$appalachian, pop = r$population,
       overdose = r$overdose, suicide = r$suicide, distress = r$distress,
       mh = round(r$mh_providers, 1), uninsured = r$uninsured, income = r$income,
       rural = r$rural, risk = r$risk_score, rank = r$risk_rank, riskLevel = r$risk_level,
       gap = r$service_gap, gapLevel = r$service_level, priority = r$priority,
       cluster = r$cluster,
       prev = if (is.null(PREV)) NULL else as.list(PREV[PREV$fips == r$fips, c("overdose", "suicide", "mh", "uninsured")]),
       ci = if (is.null(EXTRAS)) NULL else EXTRAS$ext[[r$fips]], d = paths[i])
})
photo <- if (file.exists(AUTHOR_PHOTO)) paste0("data:image/jpeg;base64,",
  jsonlite::base64_enc(readBin(AUTHOR_PHOTO, "raw", file.size(AUTHOR_PHOTO)))) else ""
json <- toJSON(list(counties = recs, w = W, h = H, sample = is_sample, label = DATA_LABEL,
                    moran = global_I, version = APP_VERSION, years = YEARS,
                    prevYears = if (SUPP_USED) PREV_YEARS else NULL,
                    prevBench = PREV_BENCH,
                    bench = if (is.null(EXTRAS)) NULL else list(ky = EXTRAS$ky, us = EXTRAS$us),
                    states = if (is.null(EXTRAS)) NULL else EXTRAS$states,
                    author = list(name = AUTHOR_NAME, role = AUTHOR_ROLE, title = AUTHOR_TITLE, email = AUTHOR_EMAIL, photo = photo),
                    built = format(Sys.Date(), "%d %B %Y")),
               auto_unbox = TRUE, na = "null", digits = NA)

# Step 12: Write the web page from the HTML template and save it
tpl  <- paste(readLines("template.html", warn = FALSE), collapse = "\n")
page <- sub("__DATA__", json, tpl, fixed = TRUE)
writeLines(page, file.path(OUT_DIR, "index.html"), useBytes = TRUE)
cat("Done. Open", file.path(OUT_DIR, "index.html"), "in a browser.\n")
