fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## Mac

### mac upload_build

```sh
[bundle exec] fastlane mac upload_build
```

Upload build/speedwidget.pkg (made by build-app.sh) to App Store Connect / TestFlight.

### mac wait_for_build

```sh
[bundle exec] fastlane mac wait_for_build
```

Wait until the built version/build is VALID in App Store Connect.

### mac upload_metadata

```sh
[bundle exec] fastlane mac upload_metadata
```

Create/update the App Store version and push metadata + screenshots.

### mac publish_privacy

```sh
[bundle exec] fastlane mac publish_privacy
```

Publish the App Privacy answer 'Data Not Collected' (spaceship recipe proven in cable-detective).

### mac submit_for_review

```sh
[bundle exec] fastlane mac submit_for_review
```

Submit the built version for review; manual release so Franz decides go-live.

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
