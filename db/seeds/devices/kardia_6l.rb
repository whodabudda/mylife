# Kardia 6L: supplies EKG recordings by PDF upload. Its metrics come from the
# "ecg" measurement type (db/seeds/catalog/ecg.rb), so this file only
# describes the device. Premium because PDF extraction may call AI when
# Kardia's layout changes.

CatalogSeed.device(
  key:               "kardia_6l",
  name:              "KardiaMobile 6L",
  manufacturer:      "AliveCor",
  import_method:     "pdf_upload",
  premium:           true,
  verified:          true,
  active:            true,
  measurement_types: %w(ecg)
)
