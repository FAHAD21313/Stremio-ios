# Native Library on iOS

The Library tab in the main app uses a Swift collection view for posters. The existing
title, filter chips, order sheet and empty states use the same layout on both renderers.
The C Library owns filters, counts, sorting, collections, progress and profile-scoped data.
Selecting a poster calls the existing title or playback route. Press and hold a title,
or right-click it, to open the existing card actions. VoiceOver exposes them as a custom action.

The surrounding app navigation, sheets, player and sidebars still use their existing
controllers. Library yields to them during overlays and transitions, detaches from the
host when leaving the tab and keeps its scroll position on return. Use `SB_LEGACY_LIBRARY=1` in a development launch to
compare the previous renderer in the same app. Artwork uses the existing C fetch and
disk cache policy. Downsampling and fetch run on bounded workers with a decoded memory
cache. The app pumps the same C services in foreground and background order independently
of Library's render code.

Run `bash tests/iosservices/run.sh` to exercise service dispatch order, HTTP and file
callbacks, and disk persistence without starting SDL. Run **iOS IPA** manually from
Actions. A successful build on `main` publishes the unsigned app as **Nightly #<build
number>**. CI omits private integration keys.

## Device acceptance

- Compare the seven Library filters and their counts, all four sort orders, empty
  states, playback and download marks, and collection cards with the previous Nightly.
- Open titles, return to the same position, and check the shared card menu, including
  remove, watched status, downloads, sources and iPad film windows where available.
- Check switching profiles, restoration after backgrounding, VoiceOver, Arabic RTL,
  larger text, iPad resizing, and pointer and keyboard navigation.
- Compare fast scrolling and memory on identical libraries and device settings with
  warm and cold artwork caches. Build success leaves the device checks open.
- On an iPad, scroll Settings past its title and enter and leave several subpages. Check
  fast scrolling and swipe-back after entering from both Home and Library.

## Settings and iPad sidebar

Settings pages and the iPad sidebar use UIKit tables. Settings uses the existing
store keys, option definitions and action handlers. The sidebar uses the current
Library counts, active profile and cast targets. The foreground loop keeps
pumping services while these native surfaces own the frame. Download capacity,
preview artwork and font loading run off the main thread.

Addon management, external player selection, download deletion confirmation,
log sharing and release notes are Settings routes on the same native stack.
Arrange rows loads preview posters for visible rows through the bounded artwork
queue. Shared profile and cast flows still use the original presenters. Check
returning to the same list position after opening those screens.

- On iPad, scroll Settings and the sidebar, resize the window, dismiss the sidebar
  by tapping outside, open each sidebar route and switch profiles with and without
  a PIN. Verify the cast list and the already-connected action.
- Verify saving Settings values from a fresh install and from existing data.
  Check external player choices, the Downloads folder picker and its cancel path,
  Appearance swatches, rearranging Home rows, subtitle fonts and About.
