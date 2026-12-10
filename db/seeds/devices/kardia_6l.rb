# Kardia 6L: device row, the system units it needs, and its metric catalog.
#
# Safe to run repeatedly (rails devices:seed). Existing rows are found by their
# stable keys and updated; nothing is deleted, and users' own metrics are
# never touched. Users get a Metric row only when they choose to track one of
# these in Settings.
#
# Catalog keys must match the extractor output: tools/kardia/kardia_extract.py
# (see tools/kardia/README.md for the definitions).

system_id = Duser.system_user

# Units, keyed by the unit string the extractor reports. Existing system units
# are reused by name; missing ones are created as system-supplied units.
units = {
  "bpm"         => { name: "Beats per Minute",     displ_name: "beats/min" },
  "ms"          => { name: "Milliseconds",         displ_name: "ms" },
  "count"       => { name: "Count",                displ_name: "count" },
  "count/10min" => { name: "Count per 10 Minutes", displ_name: "per 10 min" },
  "uV"          => { name: "Microvolts",           displ_name: "uV" },
}.transform_values do |attrs|
  Unit.find_by(name: attrs[:name], duser_id: system_id) ||
    Unit.create!(attrs.merge(duser_id: system_id))
end

device = Device.find_or_initialize_by(key: "kardia_6l")
device.update!(
  name:          "KardiaMobile 6L",
  manufacturer:  "AliveCor",
  import_method: "pdf_upload",
  premium:       true,
  active:        true
)

catalog = [
  # key,              default metric name,      unit,          experimental, description
  ["heart_rate_bpm",  "EKG Heart Rate",          "bpm",         false, "Mean heart rate over the recording"],
  ["rr_mean_ms",      "EKG RR Interval",         "ms",          false, "Mean time between beats"],
  ["hrv_sdnn_ms",     "EKG HRV (SDNN)",          "ms",          false, "Heart-rate variability (SDNN) over normal beats; short recording, for trends only"],
  ["hrv_rmssd_ms",    "EKG HRV (RMSSD)",         "ms",          false, "Heart-rate variability (RMSSD) over normal beats; short recording, for trends only"],
  ["qrs_ms",          "EKG QRS Duration",        "ms",          false, "Average QRS width (median beat)"],
  ["qt_ms",           "EKG QT Interval",         "ms",          false, "Average QT interval (median beat)"],
  ["qtc_ms",          "EKG QTc (Bazett)",        "ms",          false, "QT corrected for heart rate (Bazett)"],
  ["pr_ms",           "EKG PR Interval",         "ms",          true,  "Average PR interval; experimental because Kardia P waves are small"],
  ["ectopic_beats",   "EKG Early Beats",         "count",       false, "Beats more than 20% early in the recording"],
  ["pvc_count",       "EKG PVCs",                "count",       false, "Early beats whose shape differs from normal beats"],
  ["pvc_per_10min",   "EKG PVCs per 10 min",     "count/10min", false, "PVC count scaled to a 10-minute rate"],
  ["r_amp_lead1_uv",  "EKG R-Wave Height",       "uV",          false, "Typical R-wave height, lead I"],
]

catalog.each_with_index do |(key, name, unit, experimental, description), i|
  dm = device.device_metrics.find_or_initialize_by(key: key)
  dm.update!(name: name, unit: units.fetch(unit), experimental: experimental,
             description: description, series_type: "metric", position: i + 1)
end

puts "Kardia 6L: #{device.device_metrics.count} device metrics; units #{units.values.map(&:id).inspect}"
