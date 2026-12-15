## Working in Claude Code cloud sessions (Clabile Android kit)

- In cloud sessions a SessionStart hook (`.claude/hooks/android-sdk.sh`) looks for the Android SDK, installs it when the environment allows `dl.google.com`, and writes `local.properties`. Never commit `local.properties`.
- When the hook says the SDK is ready, build and run the unit tests before pushing, with the commands this repo's CLAUDE.md or README gives (often `./gradlew assembleDebug` and `./gradlew testDebugUnitTest`).
- When it says there is no SDK, don't look for other ways to get one. Push to a branch and let GitHub Actions build and test the change, then check the run's result.
- Cloud sessions have no emulator or device: list what still needs checking on the real device.
- GitHub Actions publishes this repo's APK as a GitHub Release, so a merged change can be installed from a phone or TV.
