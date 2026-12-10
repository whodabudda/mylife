# EKG recording: one set of metrics per recording, from any device that
# supplies EKG traces. Metric keys must match the extractor output:
# tools/kardia/kardia_extract.py (definitions in tools/kardia/README.md).

units = CatalogSeed.units(
  "bpm"         => { name: "Beats per Minute",     displ_name: "beats/min" },
  "ms"          => { name: "Milliseconds",         displ_name: "ms" },
  "count"       => { name: "Count",                displ_name: "count" },
  "count/10min" => { name: "Count per 10 Minutes", displ_name: "per 10 min" },
  "uV"          => { name: "Microvolts",           displ_name: "uV" },
)

CatalogSeed.measurement_type(
  key:         "ecg",
  name:        "EKG recording",
  aggregation: "per_recording",
  description: "A single EKG recording, e.g. 30 seconds from a personal EKG device",
  units:       units,
  metrics: [
    # key,              default metric name,      unit,          experimental, description
    ["heart_rate_bpm",  "EKG Heart Rate",          "bpm",         false, "Mean heart rate over the recording"],
    ["rr_mean_ms",      "EKG RR Interval",         "ms",          false, "Mean time between beats"],
    ["hrv_sdnn_ms",     "EKG HRV (SDNN)",          "ms",          false, "Heart-rate variability (SDNN) over normal beats; short recording, for trends only"],
    ["hrv_rmssd_ms",    "EKG HRV (RMSSD)",         "ms",          false, "Heart-rate variability (RMSSD) over normal beats; short recording, for trends only"],
    ["qrs_ms",          "EKG QRS Duration",        "ms",          false, "Average QRS width (median beat)"],
    ["qt_ms",           "EKG QT Interval",         "ms",          false, "Average QT interval (median beat)"],
    ["qtc_ms",          "EKG QTc (Bazett)",        "ms",          false, "QT corrected for heart rate (Bazett)"],
    ["pr_ms",           "EKG PR Interval",         "ms",          true,  "Average PR interval; experimental because P waves can be small"],
    ["ectopic_beats",   "EKG Early Beats",         "count",       false, "Beats more than 20% early in the recording"],
    ["pvc_count",       "EKG PVCs",                "count",       false, "Early beats whose shape differs from normal beats"],
    ["pvc_per_10min",   "EKG PVCs per 10 min",     "count/10min", false, "PVC count scaled to a 10-minute rate"],
    ["r_amp_lead1_uv",  "EKG R-Wave Height",       "uV",          false, "Typical R-wave height, lead I"],
  ]
)
