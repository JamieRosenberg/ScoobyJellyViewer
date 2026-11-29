# Benchmarks (Jelly Star, Android 16, scrcpy 5.0.1, 2026-11-29)

The **phone's encoder is the limit, not the link.** Measured with a Firefox test page on the second screen. "Normal" means UI-style movement; "worst" means full-screen random noise.

## Links
| | Real transfer speed | Notes |
|---|---|---|
| USB | 34 MB/s (~270 Mb/s) | The phone is USB 2.0 only (480 Mb/s link) |
| Wi-Fi | 26 MB/s (~210 Mb/s) | Phone on 5 GHz 11ac; 6.6 ms average ping while streaming |

## Second screen fps
| Size | Content | USB | Wi-Fi | Data used |
|---|---|---|---|---|
| 1312×1080 | normal | 60 | 60 | 2.5 Mb/s |
| 1920×1080 | normal | 59 | 55 | 2.4 Mb/s |
| 2560×1440 | normal | 55 | — | 4.7 Mb/s |
| 2560×1440 + mirror | normal | 54 | 54 | 4.7 Mb/s |
| 1920×1080 | worst (16M) | 57 | 54 | 25 Mb/s |
| 2560×1440 | worst (32M) | 50 | 51 | 32 Mb/s |
| asked for 3840×2160 | capped at 2560×1440 | 46 | — | — |

## Two busy screens at once
| Both animating | fps each |
|---|---|
| 2 × 1920×1080 | 40 |
| 2 × 2560×1440 | 35 |

The mirror is small (480×854) and usually static, so in practice the mirror plus a 1440p second screen holds about 54 fps.

## Encoder (from `/vendor/etc/media_codecs_c2.xml`)
- Maximum 2560×1440 per stream, up to 10 streams, rated for 1080p at 60 fps.

## Recording (a third stream)
The hardware encoder (`c2.mtk.avc.encoder`) refuses a third stream while the mirror and second screen run (`MediaCodec$CodecException`). The software encoder `c2.android.avc.encoder` works alongside them: 480×854 at about 36 fps.
