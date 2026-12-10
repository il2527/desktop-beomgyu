# Desktop Beomgyu 1.2.0 native source

Run `./build.sh` on Apple silicon macOS with Xcode Command Line Tools. The build uses AppKit and WebKit, bundles the conversation and photo rigs from interface-source, and ad-hoc signs build/Beomgyu Desktop.app. No npm packages or network services are required. The desktop app loads only bubble.html and sprite.html, never the full web interface.

The native bridge accepts only local main-frame messages from the bundled interface. File operations require explicit selection/drop and confirmation. No live AI is connected. The app is not notarized by Apple. The ZIP quickstart describes controls and limitations.
