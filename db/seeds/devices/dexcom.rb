# Dexcom CGMs, connected through the Dexcom API (My Life pulls the user's data
# after they approve access). Supplies continuous glucose. Not premium: there
# is no AI cost per import.

CatalogSeed.device(
  key:               "dexcom",
  name:              "Dexcom CGM (G6, G7, ONE+)",
  manufacturer:      "Dexcom",
  import_method:     "vendor_oauth",
  premium:           false,
  verified:          true,
  active:            true,
  measurement_types: %w(glucose)
)
