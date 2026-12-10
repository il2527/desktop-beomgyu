# Desktop Beomgyu 1.1.0 native source

Run `./build.sh` on Apple silicon macOS with Xcode Command Line Tools. The build uses AppKit and WebKit, bundles the interface-source snapshot and approved character assets, and ad-hoc signs build/Beomgyu Desktop.app. It requires no npm dependencies or network services. The native bridge accepts only local main-frame messages from the bundled interface. Native file operations require a file selection or drop and a confirmation. The web preview never handles real files.

The packaged source snapshot matches the public website at release time; build/ artifacts and local user preferences are not source inputs. The app has not been notarized by Apple. The original Hug face/media are retained. Main website stays four files; the native source lives on this archive branch.
