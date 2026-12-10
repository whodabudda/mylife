# Continuous glucose: one set of metrics per day, from any CGM (Dexcom,
# Libre, Stelo, ...). The metrics follow the international consensus on
# CGM time in range (Battelino et al., Diabetes Care 2019). Readings are
# summarized in mg/dL; mmol/L input is converted first.
#
# Note: GMI and the percentages need decimals, which arrive with story 1.3
# (decimal duser_metrics.value). Until then they would be rounded.
# Names avoid non-Latin-1 characters because user metrics live in latin1 tables.

units = CatalogSeed.units(
  "mg/dL" => { name: "Milligrams per Deciliter", displ_name: "mg/dL" },
  "%"     => { name: "Percent",                  displ_name: "%" },
)

CatalogSeed.measurement_type(
  key:         "glucose",
  name:        "Continuous glucose",
  aggregation: "daily",
  description: "Glucose readings every few minutes from a continuous glucose monitor (CGM), summarized per day",
  units:       units,
  metrics: [
    # key,             default metric name,          unit,    experimental, description
    ["mean_mgdl",      "Glucose Average",            "mg/dL", false, "Mean glucose for the day"],
    ["gmi_pct",        "Glucose Management Indicator", "%",   false, "Estimated A1c from mean glucose (GMI = 3.31 + 0.02392 x mean mg/dL); meaningful over 14+ days"],
    ["cv_pct",         "Glucose Variability (CV)",   "%",     false, "Coefficient of variation: standard deviation / mean"],
    ["tir_pct",        "Time in Range 70-180",       "%",     false, "Share of readings from 70 to 180 mg/dL"],
    ["tbr_70_pct",     "Time Below 70",              "%",     false, "Share of readings below 70 mg/dL (includes below 54)"],
    ["tbr_54_pct",     "Time Below 54",              "%",     false, "Share of readings below 54 mg/dL"],
    ["tar_180_pct",    "Time Above 180",             "%",     false, "Share of readings above 180 mg/dL (includes above 250)"],
    ["tar_250_pct",    "Time Above 250",             "%",     false, "Share of readings above 250 mg/dL"],
    ["wear_pct",       "CGM Wear Time",              "%",     false, "Share of the day with readings; days under 70% are not summarized"],
  ]
)
