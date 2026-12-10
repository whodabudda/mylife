# Kardia EKG PDF extractor (proof of concept)

Turns a Kardia 6L PDF export into **candidate mylife metrics** for one recording: averages and exception counts that mylife can track against the user's own baseline.

**Not diagnostic.** The numbers are computed by this tool, not by Kardia or a clinician. Treat them as personal trend data only.

## Run

From the mylife repo root:

```bash
docker compose -f docker/compose.yml --profile tools build ecg                  # once
docker compose -f docker/compose.yml run --rm ecg /data/<file>.pdf              # JSON on stdout
```

- `/data` is `~/sites/health-private`, mounted read-only. To use another folder, set `KARDIA_DATA_DIR`.
- The container has **no network** (`network_mode: none`).
- `--debug <path>` writes the median beats and the measured wave points, for plotting. That file contains waveform data but no personal details.

Exit code `0` means `status: ok`. Exit code `2` means `status: layout_unrecognised` (see "When Kardia changes its PDF").

## How it works

1. **Parse:** the PDF stores each lead as a vector polyline at Kardia's native 300 Hz. The tool reads the drawing data directly; no PDF library is needed. Everything specific to Kardia's format lives in a **layout profile**, [layouts/kardia_6l_v1.json](layouts/kardia_6l_v1.json): markers, lead order, scale, and header patterns with their aliases.
2. **Validation gate:** a profile is used only if all of these hold:
   - the point spacing is 300 Hz
   - the sample count matches the printed duration
   - the profile's scale matches the printed paper scale ("25mm/s, 10mm/mV")
   - Einthoven's law holds (II = I + III)
3. **Header:** only recorded time, duration, Kardia's heart rate, its determination and the scale are read. **Name, sex, age and date of birth are never read into the output.**
4. **Measure** (leads I and II):
   - R peaks are detected; clipped beats at the edges and tiny false peaks are dropped.
   - Beats more than 20% early count as *premature*. The normal beats are averaged into a **median beat** per lead.
   - PR, QRS and QT are measured once, on that median beat, the way clinical EKG software does.
   - A premature beat whose QRS shape correlates < 0.80 with the median beat counts as a **PVC**.

## Candidate catalog

These are stable keys. Each user picks which ones to track, and mylife links its metrics to the keys, never to PDF wording. All values are integers.

| Key | Unit | Meaning |
|---|---|---|
| `heart_rate_bpm` | bpm | mean heart rate over the recording |
| `rr_mean_ms` | ms | mean beat-to-beat interval |
| `hrv_sdnn_ms`, `hrv_rmssd_ms` | ms | heart-rate variability over normal beats. With 30 s recordings this is "ultra-short-term" HRV, useful for trends only. |
| `qrs_ms` | ms | QRS width on the median beat |
| `qt_ms`, `qtc_ms` | ms | QT, and QT corrected for heart rate (Bazett) |
| `pr_ms` | ms | PR interval. **Experimental:** Kardia P waves are small, so the onset is uncertain. Reported only if the P wave is ≥ 40 µV. |
| `ectopic_beats` | count | beats > 20% early |
| `pvc_count`, `pvc_per_10min` | count | premature beats whose shape differs from normal |
| `r_amp_lead1_uv` | µV | typical R-wave height, lead I |

A metric that can't be measured reliably is left out and listed under `warnings` with a reason. The others are still returned.

## When Kardia changes its PDF

When no profile passes the validation gate, the output is `layout_unrecognised`. It lists each profile's failures and gives a **structure summary**: page text with personal details redacted, and drawing-stream statistics. A new profile is written from that summary (later, proposed by AI) and **accepted only if it passes the same gate**. A PDF label rename means a new alias in the profile. No stored readings change.

## Sample results

Validated against one real recording, kept outside the repo in `health-private/`: computed heart rate within 1 bpm of Kardia's, Einthoven checks (II = I + III, aVR) within 0.013 mV. Personal results are not recorded here.
