# mbelib-neo

This folder holds the part of [mbelib-neo](https://github.com/arancormonk/mbelib-neo) that decodes D-STAR voice. It is version 2.6.16, commit 4fd42bd0fe379c4cbef8ab7b5a8b6a06c5e11385. The `pffft` folder holds pffft-neo, a library that mbelib-neo uses.

## Licenses

- mbelib-neo and pffft-neo are under the GNU General Public License, version 2 or later.
- Parts of mbelib-neo come from mbelib, under the ISC license.
- Parts of pffft-neo come from PFFFT, under its own license.

The full texts are in the `LICENSES` folder. They are also inside the app, in `Contents/Resources`.

## What Was Left Out

- The TETRA decoder, because its authors could not confirm that its tables may be shared
- The encoders, the P25 and ProVoice frame formats that D-STAR does not need, and the tests
- The faster versions for particular processors

A few P25 and DMR files are still here because the D-STAR decoder calls them.

## What Was Changed

One change was made on 28 December 2026, in `src/core/mbelib.c`. A table that the decoder makes for each thread is now freed when the thread ends.

## Patents

The authors of mbelib-neo say that its licenses do not settle any patent rights. Their notes are in the `legal` folder of their project.
