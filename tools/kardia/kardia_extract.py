#!/usr/bin/env python3
"""Kardia EKG PDF -> candidate mylife metrics (JSON on stdout).

Proof of concept. Not diagnostic: it produces per-recording averages and
exception counts that mylife can track against the user's own baseline.

Usage:  kardia_extract.py <file.pdf> [--layouts DIR]

Output statuses:
  ok                   - metrics computed (some may be listed under "warnings")
  layout_unrecognised  - no layout profile passed validation; a PHI-redacted
                         structural "fingerprint" is included so a new profile
                         can be written (later: proposed by AI, then re-validated)

Personal data (name, sex, age, date of birth) is never read into the output.
"""
import argparse
import json
import math
import os
import re
import subprocess
import sys
import zlib
from collections import Counter
from datetime import datetime

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))

# ---------------------------------------------------------------- PDF parsing

OBJ_RE = re.compile(rb"(\d+) 0 obj\s*<<(.*?)>>\s*stream\r?\n", re.S)
POINT_RE = re.compile(r"(-?[\d.]+) (-?[\d.]+) ([ml])\b")


def content_streams(pdf_bytes):
    """Yield (object id, decoded text) for every Flate-compressed stream."""
    for m in OBJ_RE.finditer(pdf_bytes):
        if b"FlateDecode" not in m.group(2):
            continue
        start = m.end()
        end = pdf_bytes.find(b"endstream", start)
        try:
            yield int(m.group(1)), zlib.decompress(pdf_bytes[start:end]).decode("latin1")
        except zlib.error:
            continue


def page_texts(path):
    """Text per page via pdftotext (poppler)."""
    out = subprocess.run(["pdftotext", "-layout", path, "-"], capture_output=True, text=True, check=True).stdout
    return out.split("\f")


def extract_traces(streams, layout):
    """Return {lead: np.array(mV)} and per-block x steps, or raise ValueError."""
    tp = layout["trace_page"]
    leads = layout["leads"]
    sig = {lead: [] for lead in leads}
    steps = []
    pages = [raw for _, raw in streams if raw.count(tp["block_start"]) == tp["blocks_per_page"]]
    if not pages:
        raise ValueError("no trace pages found (block marker %r)" % tp["block_start"])
    for raw in pages:
        blocks = raw.split(tp["block_start"])[1:]
        for lead, block in zip(leads, blocks):
            block = block.split(tp["block_end"])[0]
            pts = [(float(x), float(y)) for x, y, op in POINT_RE.findall(block) if op == "l"]
            if len(pts) < 10:
                raise ValueError("trace block for lead %s has only %d points" % (lead, len(pts)))
            xs = np.array([p[0] for p in pts])
            ys = np.array([p[1] for p in pts])
            steps.append(float(np.median(np.diff(xs))))
            sign = 1.0 if layout["y_flipped"] else -1.0
            mv = sign * (np.median(ys) - ys) / layout["pt_per_mv"]
            sig[lead].append(mv)
    return {lead: np.concatenate(parts) for lead, parts in sig.items()}, steps, len(pages)


def read_header(texts, layout):
    """Extract only the allow-listed header values; returns {catalog_key: value}."""
    idx = layout["header_page"] - 1
    text = texts[idx] if idx < len(texts) else ""
    found = {}
    for label, pattern in layout["header_patterns"].items():
        m = None
        for line in text.splitlines():
            m = re.search(pattern, line.strip())
            if m:
                break
        if m:
            found[layout["aliases"][label]] = m.group("value").strip()
    if "recorded_at" in found:
        found["recorded_at"] = datetime.strptime(found["recorded_at"], layout["recorded_format"]).isoformat()
    for k in ("duration_s", "reported_heart_rate_bpm"):
        if k in found:
            found[k] = int(found[k])
    return found


# ---------------------------------------------------------------- validation

def validate(sig, steps, header, layout):
    """Return list of failure strings (empty = passed)."""
    fails = []
    fs = layout["sampling_rate_hz"]
    want_step = layout["x_step_pt"]
    if any(abs(s - want_step) > 0.01 * want_step for s in steps):
        fails.append("x step %s differs from expected %.6f pt" % (sorted(set(round(s, 6) for s in steps)), want_step))
    lens = {len(v) for v in sig.values()}
    if len(lens) != 1:
        fails.append("leads have different lengths %s" % sorted(lens))
    n = min(lens)
    dur = header.get("duration_s")
    if dur is None:
        fails.append("duration not found in header")
    elif abs(n / fs - dur) > 1.0:
        fails.append("%.1f s of samples but header says %d s" % (n / fs, dur))
    m = re.match(r"(\d+)mm/s,\s*(\d+)mm/mV", header.get("scale", ""))
    if not m:
        fails.append("paper scale (mm/s, mm/mV) not found in header")
    else:
        pt_per_mm = 72 / 25.4
        if abs(int(m.group(2)) * pt_per_mm - layout["pt_per_mv"]) > 0.01 * layout["pt_per_mv"]:
            fails.append("profile pt_per_mv %.3f does not match printed scale %s mm/mV" % (layout["pt_per_mv"], m.group(2)))
        if abs(int(m.group(1)) * pt_per_mm / fs - want_step) > 0.01 * want_step:
            fails.append("profile x_step %.6f does not match printed %s mm/s at %d Hz" % (want_step, m.group(1), fs))
    if {"I", "II", "III"} <= sig.keys():
        I, II, III = (sig[k][:n] for k in ("I", "II", "III"))
        resid = float(np.sqrt(np.mean((II - (I + III)) ** 2)))
        if resid > 0.05:
            fails.append("Einthoven check failed: rms(II-(I+III)) = %.3f mV" % resid)
    return fails


# ---------------------------------------------------------------- analysis

PRE_S, POST_S = 0.45, 0.60          # template window around each R peak


def detect_beats(clean_i, fs):
    """R peaks on lead I, dropping clipped beats at the edges and tiny false peaks."""
    import neurokit2 as nk

    _, info = nk.ecg_peaks(clean_i, sampling_rate=fs)
    r = np.asarray(info["ECG_R_Peaks"], dtype=int)
    pre, post = int(PRE_S * fs), int(POST_S * fs)
    r = r[(r - pre >= 0) & (r + post <= len(clean_i))]
    if len(r) < 4:
        raise ValueError("only %d full beats detected" % len(r))
    amp = clean_i[r]
    r = r[amp >= 0.5 * np.median(amp)]
    if len(r) < 4:
        raise ValueError("only %d beats after amplitude filter" % len(r))
    return r


def build_templates(clean, r, normal, fs):
    """Median beat per lead from normal (non-premature) beats; returns dict and time axis (ms)."""
    pre, post = int(PRE_S * fs), int(POST_S * fs)
    tmpl = {}
    for lead, x in clean.items():
        segs = np.array([x[p - pre:p + post] for p in r[normal]])
        tmpl[lead] = np.median(segs, axis=0)
    t_ms = np.arange(-pre, post) * 1000.0 / fs
    return tmpl, t_ms, pre


def delineate_template(tmpl, t_ms, zero, fs):
    """Fiducial points (indices into the template) using leads I and II.

    QRS onset/offset: combined absolute slope of I and II falls below 10% of its peak.
    T end: tangent at the steepest T down-slope crossing the level the trace settles
           to after the T wave (more robust than the PR level after baseline filtering).
    P onset: largest positive bump above a straight baseline drawn across the PR window;
             onset where it falls to 20% of its height. Experimental: Kardia P waves are small.
    """
    I, II = tmpl["I"], tmpl["II"]
    win = max(1, int(0.010 * fs))  # 10 ms smoothing
    kern = np.ones(win) / win
    slope = np.convolve(np.abs(np.gradient(I)) + np.abs(np.gradient(II)), kern, mode="same")
    r = zero + int(np.argmax(np.abs(I[zero - int(0.05 * fs):zero + int(0.05 * fs)]))) - int(0.05 * fs)
    qrs_peak_slope = slope[r - int(0.06 * fs):r + int(0.06 * fs)].max()
    thr = 0.10 * qrs_peak_slope
    on = r
    while on > r - int(0.12 * fs) and slope[on] > thr:
        on -= 1
    off = r
    while off < r + int(0.16 * fs) and slope[off] > thr:
        off += 1
    pts = {"qrs_on": on, "qrs_off": off}

    # Isoelectric level per lead: PR segment just before QRS onset
    iso = {k: float(np.median(v[max(0, on - int(0.04 * fs)):on - int(0.01 * fs)])) for k, v in (("I", I), ("II", II))}

    # T wave on the lead with the larger T
    t_lo, t_hi = off + int(0.08 * fs), min(len(I) - 1, zero + int(0.55 * fs))
    lead = max(("I", "II"), key=lambda k: np.abs(tmpl[k][t_lo:t_hi] - iso[k]).max())
    x = tmpl[lead] - iso[lead]
    tp = t_lo + int(np.argmax(np.abs(x[t_lo:t_hi])))
    sign = np.sign(x[tp])
    d = np.gradient(x)
    after = slice(tp, min(len(x) - 1, tp + int(0.20 * fs)))
    k = tp + int(np.argmin(sign * d[after]))           # steepest return toward baseline
    lvl_win = x[min(len(x) - 1, tp + int(0.12 * fs)):min(len(x), tp + int(0.22 * fs))]
    level = float(np.median(lvl_win)) if len(lvl_win) else 0.0
    if sign * d[k] < 0:
        t_end = k + (level - x[k]) / d[k]              # tangent meets the post-T level
        if tp < t_end < len(x):
            pts["t_end"] = int(round(t_end))
            pts["t_lead"] = lead
            pts["t_amp_mv"] = float(abs(x[tp]))

    # P wave: positive bump above a straight baseline across the PR window
    p_lo, p_hi = max(0, on - int(0.35 * fs)), on - int(0.04 * fs)
    best = None
    for lead in ("II", "I"):
        y = tmpl[lead][p_lo:on + 1]
        base = np.linspace(y[0], y[-1], len(y))
        x = y - base
        pp = int(np.argmax(x[:p_hi - p_lo]))
        if best is None or x[pp] > best[2]:
            best = (lead, x, float(x[pp]), pp)
    lead, x, amp, pp = best
    pts["p_amp_mv"] = amp
    if amp >= 0.04 and 0 < pp:                          # 40 uV: smaller is not measurable here
        j = pp
        while j > 0 and x[j] > 0.2 * amp:
            j -= 1
        if j > 0:
            pts["p_on"] = p_lo + j
            pts["p_lead"] = lead
    return pts


def beat_morphology(clean, r, tmpl, zero, fs):
    """Correlation of each beat's QRS (leads I+II) with the template."""
    a, b = int(0.06 * fs), int(0.10 * fs)
    ref = np.concatenate([tmpl["I"][zero - a:zero + b], tmpl["II"][zero - a:zero + b]])
    out = []
    for p in r:
        seg = np.concatenate([clean["I"][p - a:p + b], clean["II"][p - a:p + b]])
        out.append(float(np.corrcoef(seg, ref)[0, 1]))
    return np.array(out)


def analyse(sig, fs, duration_s, warnings):
    """Compute the candidate catalog. Values are integers (mylife value is INTEGER)."""
    import neurokit2 as nk

    clean = {k: nk.ecg_clean(v, sampling_rate=fs) for k, v in sig.items() if k in ("I", "II")}
    r = detect_beats(clean["I"], fs)
    rr = np.diff(r) / fs
    med_rr = float(np.median(rr))
    rr_before = np.concatenate([[med_rr], rr])
    premature = rr_before < 0.8 * med_rr                   # >20% early
    tmpl, t_ms, zero = build_templates(clean, r, ~premature, fs)
    pts = delineate_template(tmpl, t_ms, zero, fs)
    corr = beat_morphology(clean, r, tmpl, zero, fs)
    n_beats, n_normal = len(r), int(np.sum(~premature))
    ms = 1000.0 / fs
    out = {}

    def put(key, value, unit, n, reason=None):
        if value is None:
            warnings.append({"metric": key, "reason": reason or "could not be measured"})
        else:
            out[key] = {"value": int(round(value)), "unit": unit, "n_beats": n}

    normal_rr = rr[(rr >= 0.8 * med_rr) & (rr <= 1.2 * med_rr)]
    put("heart_rate_bpm", 60.0 / float(np.mean(rr)), "bpm", n_beats)
    put("rr_mean_ms", float(np.mean(rr)) * 1000, "ms", len(rr))
    enough = len(normal_rr) >= 3
    put("hrv_sdnn_ms", float(np.std(normal_rr * 1000, ddof=1)) if enough else None, "ms", len(normal_rr), "fewer than 3 normal RR intervals")
    put("hrv_rmssd_ms", float(np.sqrt(np.mean(np.diff(normal_rr * 1000) ** 2))) if enough else None, "ms", len(normal_rr), "fewer than 3 normal RR intervals")

    qrs = (pts["qrs_off"] - pts["qrs_on"]) * ms
    put("qrs_ms", qrs if 40 <= qrs <= 200 else None, "ms", n_normal, "QRS width %d ms outside 40-200, not trusted" % qrs)
    if "p_on" in pts:
        pr = (pts["qrs_on"] - pts["p_on"]) * ms
        put("pr_ms", pr if 80 <= pr <= 400 else None, "ms", n_normal, "PR %d ms outside 80-400, not trusted" % pr)
    else:
        put("pr_ms", None, "ms", 0, "P wave too small to measure (%.0f uV)" % (1000 * pts.get("p_amp_mv", 0)))
    if "t_end" in pts:
        qt = (pts["t_end"] - pts["qrs_on"]) * ms
        ok = 250 <= qt <= 650
        put("qt_ms", qt if ok else None, "ms", n_normal, "QT %d ms outside 250-650, not trusted" % qt)
        put("qtc_ms", qt / math.sqrt(med_rr) if ok else None, "ms", n_normal, "depends on QT")
    else:
        put("qt_ms", None, "ms", 0, "T-wave end not found")
        put("qtc_ms", None, "ms", 0, "T-wave end not found")

    # Exceptions: premature beats; PVC = premature and QRS shape unlike the normal template
    pvc = premature & (corr < 0.80)
    out["ectopic_beats"] = {"value": int(np.sum(premature)), "unit": "count", "n_beats": n_beats}
    out["pvc_count"] = {"value": int(np.sum(pvc)), "unit": "count", "n_beats": n_beats}
    out["pvc_per_10min"] = {"value": int(round(np.sum(pvc) * 600.0 / duration_s)), "unit": "count/10min", "n_beats": n_beats}
    put("r_amp_lead1_uv", float(np.median(clean["I"][r])) * 1000, "uV", n_beats)

    debug = {"template": {k: v.tolist() for k, v in tmpl.items()}, "t_ms": t_ms.tolist(), "points": pts,
             "r": r.tolist(), "premature": premature.tolist(), "corr": corr.tolist(), "clean_I": clean["I"].tolist()}
    return out, debug


# ---------------------------------------------------------------- fingerprint

def fingerprint(path, pdf_bytes, texts, streams, layout_for_redaction):
    """Structure-only description for writing a new layout. PHI-redacted."""
    pats = [re.compile(p) for p in layout_for_redaction.get("redact_line_patterns", [])]
    red_texts = []
    for t in texts:
        lines, skip_next = [], False
        for line in t.splitlines():
            if not line.strip():
                continue
            if skip_next or any(p.search(line) for p in pats):
                lines.append("<redacted line>")
                skip_next = "Prepared for" in line
                continue
            lines.append(line.strip())
        red_texts.append(lines)
    stream_info = []
    for oid, raw in streams:
        ops = Counter(re.findall(r"\s(m|l|c|re|S|f|BT|Do)\s", raw))
        if ops["l"] + ops["c"] < 50:
            continue
        stream_info.append({
            "object": oid,
            "length": len(raw),
            "ops": dict(ops),
            "graphics_states": dict(Counter(re.findall(r"/G\d+ gs", raw))),
            "stroke_colours": dict(Counter(re.findall(r"[\d.]+ [\d.]+ [\d.]+ RG", raw))),
            "sample_ops": re.sub(r"\s+", " ", raw[raw.find(" m\n") - 40: raw.find(" m\n") + 200]) if " m\n" in raw else "",
        })
    return {"pages_text_redacted": red_texts, "drawing_streams": stream_info}


# ---------------------------------------------------------------- main

def load_layouts(d):
    for name in sorted(os.listdir(d)):
        if name.endswith(".json"):
            with open(os.path.join(d, name)) as f:
                yield json.load(f)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("pdf")
    ap.add_argument("--layouts", default=os.path.join(HERE, "layouts"))
    ap.add_argument("--debug", help="write template/fiducials JSON here (contains waveform data, no PHI)")
    args = ap.parse_args()

    with open(args.pdf, "rb") as f:
        pdf_bytes = f.read()
    streams = list(content_streams(pdf_bytes))
    texts = page_texts(args.pdf)
    layouts = list(load_layouts(args.layouts))

    attempts = []
    for layout in layouts:
        try:
            sig, steps, n_pages = extract_traces(streams, layout)
            header = read_header(texts, layout)
            fails = validate(sig, steps, header, layout)
        except ValueError as e:
            fails = [str(e)]
        if fails:
            attempts.append({"layout": layout["id"], "failures": fails})
            continue

        fs = layout["sampling_rate_hz"]
        warnings = []
        cands, debug = analyse(sig, fs, header["duration_s"], warnings)
        if args.debug:
            with open(args.debug, "w") as f:
                json.dump(debug, f)

        # Reported vs computed heart rate
        rep = header.get("reported_heart_rate_bpm")
        hr = cands.get("heart_rate_bpm", {}).get("value")
        if rep and hr and abs(rep - hr) > 3:
            warnings.append({"metric": "heart_rate_bpm", "reason": "computed %d vs Kardia-reported %d bpm" % (hr, rep)})

        print(json.dumps({
            "status": "ok",
            "layout": layout["id"],
            "recorded_at": header.get("recorded_at"),
            "duration_s": header.get("duration_s"),
            "determination": header.get("determination"),
            "reported_heart_rate_bpm": rep,
            "trace": {"leads": list(sig.keys()), "samples_per_lead": int(len(sig["I"])), "sampling_rate_hz": fs, "pages": n_pages},
            "candidates": cands,
            "warnings": warnings,
        }, indent=2))
        return 0

    print(json.dumps({
        "status": "layout_unrecognised",
        "attempts": attempts,
        "fingerprint": fingerprint(args.pdf, pdf_bytes, texts, streams, layouts[0] if layouts else {}),
    }, indent=2))
    return 2


if __name__ == "__main__":
    sys.exit(main())
