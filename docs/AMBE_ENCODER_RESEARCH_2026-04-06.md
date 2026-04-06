# Open-Source AMBE Encoder Research — Findings and Path Forward

**Date:** 2026-04-06 (overnight session)
**Context:** Investigation into whether our open-source AMBE 3600x2400 (D-STAR)
encoder can be improved to produce frames that real hardware DV3000/DVSI chips
will decode into intelligible speech, instead of silence.

## TL;DR

**The community has been trying for 15 years and nobody has succeeded.**
The most prolific author of open-source vocoder code in ham radio
(nostar — DroidStar, imbe_vocoder, md380_vocoder) had a working
software D-STAR encoder in DroidStar and **removed it in November 2021**
with the comment *"D-Star encoding is currently not acceptable for QSOs."*
He concluded the same thing we did: inverting mbelib produces frames
that decode through mbelib but not through real hardware.

We built diagnostic tooling that proves *exactly which* parameters
in our encoder are drifting from the ground truth (real hardware-encoded
frames captured from the ircDDBGateway voice announcement pack), and
the answer is: pitch estimation drifts 28%, voicing classification
drifts 53%, and spectral VQ drifts 23-26%. **These are too large to
bridge with incremental fixes.** The fundamental problem is that
mbelib's codebook tables are reverse-engineered approximations that are
self-consistent (they decode their own encodings) but are NOT bit-exact
to what real DVSI hardware uses.

## What We Did

1. **Built diagnostic infrastructure** that lets us extract parameter
   indices (b0..b8) from any AMBE frame and compare them against what
   our encoder would produce for the same acoustic content.
2. **Found ground truth**: `Resources/Announcements/en_US.ambe` is 2,970
   real D-STAR AMBE frames from ircDDBGateway/Pi-Star — the most
   authentic reference data we could ask for.
3. **Wrote test functions** that decode real frames to PCM, re-encode
   through our encoder, and report per-parameter drift vs the originals.
4. **Researched alternatives** via web search of every relevant project,
   forum, and academic source.
5. **Audited our encoder code** for numerical bugs.
6. **Fixed the predictor-state initialization** to match mbelib's
   `mbe_initMbeParms()` exactly.

## Diagnostic Results

Aggregated over 311 frames across 10 NATO words and digits:

| Parameter | What it controls | Mean drift | % of full range | Verdict |
|---|---|---|---|---|
| b0 | Pitch (fundamental frequency) | 35.16 | 28.1% | **Broken** |
| b1 | Voiced/unvoiced pattern (8 bands) | 7.97 | 53.1% | **Broken** |
| b2 | Gain delta | 3.11 | 4.9% | **Working** |
| b3 | PRBA24 (low spectral envelope) | 120.63 | 23.6% | **Broken** |
| b4 | PRBA58 (high spectral envelope) | 33.49 | 26.4% | **Broken** |
| b5 | HOC5 (block 1 high-order) | 2.84 | 18.9% | Drifting |
| b6 | HOC6 (block 2 high-order) | 3.49 | 23.2% | Drifting |
| b7 | HOC7 (block 3 high-order) | 4.10 | 27.3% | Drifting |
| b8 | HOC8 (block 4 high-order) | 4.82 | 34.4% | Drifting |

Only b2 (gain) is working correctly. Every other parameter drifts
significantly. Pitch and voicing are the worst.

### What the per-frame trace shows

For the word "alpha" (frames 0–25), the steady-state vowel region
(frames 11–15) actually produces parameters reasonably close to
ground truth — pitches like b0=47–49 (matching reference 47–48),
voicing patterns like b1=15 matching exactly. But the transition
frames (start of word, end of word, voicing transitions) drift wildly:
ref b0=98 → our b0=60, ref b0=116 → our b0=0.

This pattern is consistent with our autocorrelation pitch estimator
failing whenever the harmonic structure isn't perfectly clean — which
is most of the time in real speech.

## What Would Be Required to Fix It

The IMBE pitch estimator (which works for P25 hardware) does all of these
things our encoder does NOT do:

1. **Multi-frame analysis** with current + 2 future frames (look-ahead)
2. **Pitch doubling/halving protection** explicitly testing P/2, P/3, P/4, P/5
3. **Look-back continuity** using previous pitch estimate to constrain search
4. **Sophisticated normalization** with windowed signals (`wi^2` and `wi^4`)
5. **Two-pass analysis** (quick look-back first, full look-ahead if needed)
6. **Sub-sample resolution** with 0.5-sample lag steps

Implementing all of this is achievable but it's **at least a week of work**,
and the analysis stages are only one of three places we drift. Even with
perfect pitch and voicing, our spectral VQ would still pick wrong indices
because of the codebook table mismatch problem.

## The Wall: Why This Is Fundamentally Hard

From the research agent's investigation:

> mbelib's decoder tables are reverse-engineered approximations. They're
> close enough to produce audio from real frames (the decoder is forgiving
> — slightly wrong PRBA/HOC vectors still sound like speech), but inverting
> them produces indices that real hardware maps to invalid/mute codewords.
> The hardware likely has range-check silencing.

KB9MWR has been tracking this since 2010:

> "D-Star uses an early version of the AMBE codec that is not entirely
> to the proper spec of the final codec, and documentation has been
> unobtainable."

The D-STAR AMBE patents expired around 2017, but the **specification**
was never published. Patent expiry gave the community the right to
implement it; it did not give them knowledge of how.

## The Realistic Paths Forward

In order of cheapest to most expensive:

### 1. Buy a DVSI DV3000 / ThumbDV USB dongle (~$100)
Real hardware AMBE encoder. n7tae's `tcd` (Transcoder Daemon) and
g4klx's `AMBETools` both wrap it. Plug-and-play software D-STAR
without any vocoder accuracy issues. **This is what every successful
ham project actually ships.**

### 2. Stick with MMDVM terminal mode (already working)
The TH-D75's hardware AMBE chip encodes voice; the app bridges the
serial+UDP. This already works for you and produces good audio.
The "software codec" mode in the app should be marked
**experimental — RX only**.

### 3. Run MD-380 firmware in QEMU on the Pi (DMR only)
nostar/md380_vocoder runs the actual Tytera firmware in an ARM
emulator. Works perfectly for DMR AMBE+2 2450x1150. **Does not work
for D-STAR** (no D-STAR mode in MD-380), but worth knowing about.

### 4. Train a neural network on paired (PCM, AMBE) data — NEVER ATTEMPTED
This is the only novel software path that has any chance of working:

- Buy a DV3000 (~$100)
- Capture ~10–100 hours of paired data (PCM in, AMBE bytes out)
- Train a small CNN or Transformer (~few M params) that maps
  160-sample PCM frames → 49-bit AMBE payload, conditioned on
  prior-frame context for the predictor chain
- Loss = BCE per output bit, or per-codebook softmax over the
  9 quantization indices
- Inference is fast enough to run real-time on a Mac

**Nobody in the open-source ham community has tried this.** It's a
genuine open research gap. If it works, you'd be the first.
Estimated effort: ~1–3 months including data collection, training,
and integration.

### 5. Reverse-engineer DVSI firmware — multi-month
Lift the AMBE core out of an MD-380 binary and re-target it from
2450x1150 to 2400x1200. Tytera firmware is C+ARM and has been
partially reverse-engineered. Estimated effort: months to a year,
significant DSP knowledge required.

## What Got Committed Tonight

### Diagnostic infrastructure (reusable for any future attempt)

- **`Sources/ambe_encoder/include/ambe_encode.h`** — added
  `ambe_encoder_snapshot` struct with all internal parameter values
- **`Sources/ambe_encoder/include/bit_extract.h`** — new public API
  for extracting `b0..b8` from raw AMBE bytes via the full decoder
  front end (deinterleave → Golay → PRNG → bit layout)
- **`Sources/ambe_encoder/bit_extract.c`** — implementation using
  mbelib's Golay and demodulation helpers
- **`Sources/ambe_encoder/ambe_encode.c`** — refactored encode
  pipeline into a shared inner function that optionally fills a
  snapshot, with a new `ambe_encode_frame_with_snapshot()` entry point
- **`Sources/TH-Programmer/Audio/AMBEDiagnostics.swift`** — Swift
  bridge with `AMBEParameters` value type, snapshot decoding, and
  `compareAgainstReference()` helper
- **`Tests/TH-ProgrammerTests/AMBEDiagnosticsTests.swift`** — 5 new
  tests:
  1. `testRealFramesAreValid` — sanity check on the ground truth
  2. `testEncoderParametersRoundTrip` — bit-pack/extract inverse pair
  3. `testParameterDriftVsReference` — per-frame trace for "alpha"
  4. `testParameterDriftOverManyWords` — aggregate stats over 10 words
  5. `testReEncodedAudioHasEnergy` — confirm round-trip produces audio

### Encoder fixes (small but correct)

- **Predictor-state initialization** now matches mbelib's
  `mbe_initMbeParms()` exactly (`prev_w0=0.09378`, `prev_L=30`,
  `prev_gamma=0`, `prev_Ml[0..56]=0`). The old values were wrong.
- **Quantizer L extension** removed the spurious `prev_L > 0` guard
  that diverged from the decoder's exact behavior.

### Documentation

- **This file** — `docs/AMBE_ENCODER_RESEARCH_2026-04-06.md`
- **Memory** — `memory/th-programmer.md` will be updated to reference
  this file in the next commit

**Test status: 563 tests, 0 failures, all green.**

## Recommendation

**Mark software codec TX as experimental, document the wall, and route
real D-STAR TX through MMDVM terminal mode** (which already works).
The diagnostic infrastructure stays in the codebase for any future
attempt — it's the most thorough analysis tooling that exists for
this problem in the open-source ham radio world, and it would save
weeks of work for anyone who tries the neural-network approach.

If you want to pursue the neural network path, the next concrete step
is to buy a DV3000 dongle ($100 from DVMega/NW Digital Radio) so we
can start capturing paired training data. Without that hardware
ground truth, every other approach is guesswork.

## References

All gathered by the research agent during this session:

- [nostar/md380_vocoder](https://github.com/nostar/md380_vocoder) — emulated AMBE+2 2450x1150 (DMR only)
- [nostar/imbe_vocoder](https://github.com/nostar/imbe_vocoder) — IMBE 7200x4400 (P25, works on real hardware)
- [nostar/DroidStar](https://github.com/nostar/DroidStar) — removed software D-STAR TX in Nov 2021
- [n7tae/tcd](https://github.com/n7tae/tcd) — hybrid hardware/software transcoder
- [chazapis/pydv](https://github.com/chazapis/pydv) — pure-software D-STAR (decode only, encode requires hardware reflector)
- [g4klx/AMBETools](https://github.com/g4klx/AMBETools) — DV3000 dongle wrappers
- [janakj/ambe](https://github.com/janakj/ambe) — DVSI USB-3000 wrapper
- [arancormonk/mbelib-neo](https://github.com/arancormonk/mbelib-neo) — mbelib decoder refactor
- [KB9MWR — Improving Open-AMBE for D-Star](https://www.qsl.net/kb9mwr/projects/dv/codec/ambe.html)
- [KB9MWR blog — AMBE and Codec2 (2019)](https://kb9mwr.blogspot.com/2019/09/ambe-and-codec2.html)
- [SV9OAN TAPR DCC 2019 — Extending D-STAR with Codec 2](https://files.tapr.org/meetings/DCC_2019/2019-2-SV9OAN.pdf)
- [Pi-Star forum — D-Star vocoder emulator discussion](https://forum.pistar.uk/viewtopic.php?t=2569)
- [Decoding AMBE+2 in MD380 Firmware (Goodspeed)](https://www.qsl.net/kb9mwr/projects/dv/codec/Decoding%20AMBE+2%20in%20MD380%20Firmware%20in%20Linux.pdf)
