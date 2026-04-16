## 1.0.0

- Initial release of the Dart `gifsicle` process wrapper.
- Added `Gifsicle.isSupported()` and `GifsicleClient.isSupported()` for
  install checks.
- Added raw `run()` and `start()` process APIs for custom gifsicle workflows.
- Added parsed metadata APIs for version, size, frame count, loop count, frame
  delays, and raw `--info` output.
- Added GIF processing APIs for optimize/resize, frame deletion, lossy
  compression, animation delay, loop count, color reduction, merge, explode,
  and frame extraction.
- Added macOS, Linux, and Docker installation guidance plus local and
  Docker-backed usage examples in the README.
- Added executable-backed integration tests for support detection, metadata,
  optimize options, merge, explode, extraction, and validation errors.
