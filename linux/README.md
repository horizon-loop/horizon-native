# Linux

The Compose Desktop library (`android/horizon` `desktopMain`) and its screenshot tests on Linux, in Docker. Needs only
Docker (OrbStack or Docker Desktop on a Mac, any Docker on Linux); the image matches the host architecture (arm64 on
Apple silicon, amd64 elsewhere).

```sh
linux/run.sh                                     # :horizon:desktopTest and :gallery-desktop:test
linux/run.sh --compare                           # score the Linux shots against docs/desktop/reference
linux/run.sh :gallery-desktop:test -Phz.only=button,tree --rerun   # any Gradle arguments
```

| File | What it does |
| --- | --- |
| `Dockerfile` | Temurin JDK 21 on Ubuntu 24.04, the libraries Skiko loads (libGL, X11, fontconfig, FreeType), python3 + Pillow |
| `run.sh` | builds the image (cached after the first time) and runs Gradle in it with this checkout mounted at `/repo` |
| `entrypoint.sh` | inside the image: `./gradlew` with the init script, project cache and Kotlin dir on the Gradle volume |
| `linux-build.init.gradle.kts` | moves every project's build directory to `build/linux`, so Linux and macOS outputs never mix |

- **Shots:** `android/gallery-desktop/build/linux/hz-shots` (`<story-id>-<theme>.png` and gallery pages, 2x).
  `run.sh --compare` scores them inside the image (no Pillow needed on the host) and writes the sheets to
  `android/gallery-desktop/build/linux/compare`; from the host it is
  `python3 tools/compare.py --desktop android/gallery-desktop/build/linux/hz-shots --out /tmp/linux-cmp`.
- **Caches:** the Gradle home, build cache, project cache and Kotlin's per-project dir live in the Docker volume
  `horizon-native-gradle`. The first run downloads Gradle and the dependencies (a few minutes); later runs take about
  a minute, and up-to-date tasks are skipped (pass `--rerun` to shoot again). `docker volume rm horizon-native-gradle`
  starts over.
- **No display:** the tests render offscreen (Skia raster surface), so no Xvfb is needed.
- **No Android SDK:** only the desktop tasks run. `local.properties` (the host's `sdk.dir`) is ignored for them.
- `HZ_LINUX_IMAGE` and `HZ_LINUX_GRADLE_VOLUME` rename the image and the volume.

## Fidelity

Text is the only thing that rasterises differently per platform. The library pins it (`hzTextStyle`: grayscale
anti-aliasing, no hinting, subpixel positioning, edges blended linearly through `hzTextBrush`, like Chrome on macOS
with `-webkit-font-smoothing: antialiased`), and
the fonts load from the library jar, not the system, so fontconfig settings (hinting, `rgba`, `lcdfilter`, DPI) have no
effect on the shots. Linux (FreeType) and macOS (CoreText) shots differ on at most 0.22% of pixels, all glyph edges;
the scores against the web references are within 0.1 point of macOS for every row. Targets are the same as on macOS:
stories ≤ 3%, screens ≤ 5%, with `toggle-button` (two short labels on a small crop: glyph edges are a large share of
it) accepted at up to 3.5% on Linux (3.3–3.9% on macOS).
