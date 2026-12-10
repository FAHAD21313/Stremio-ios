# Native iOS interface

Library and Search use UIKit content, navigation and controls. The iOS binary
excludes their legacy page renderers. Both still use the C application's
account data, catalog requests, selection and playback routes. The shared card
actions now use a UIKit sheet with the existing action policy, metadata and
ratings. Cast discovery and playback controls use the shared services with native
presenters.

Downloads, sign-in and the startup screen also use UIKit. Download operations
resolve the existing title and video IDs against the C store before changing a
task. Filesystem capacity and artwork loads run off the UI thread. The service
loop delivers app update callbacks and iPad film window actions regardless of
which presenter is active. UIKit hosts the application and its playback surfaces.

Library uses the existing filter counts, four sort orders, poster grid and
viewing badges. Its native cast tray shows the receiver, playback state and
progress. Search supports the same catalog grouping, suggestions, profile-scoped
recent searches and direct links. A catalog revision protects each result tap
or hold against a late response for a previous edit. Poster decoding and image
fetches use bounded workers.

Home uses UIKit shelves for the current profile. The C application retains
catalog ordering, paging, recommendation selection, and live availability.
The rating deck uses SwiftUI with the existing watched-title and taste state.
The UIKit stream picker keeps the source request, watched state, playback,
external-player routing and download actions in the existing C services.
Collections, related titles and cast filmographies share a UIKit catalog
surface with collection playback, watched state and download actions.
The native title page uses the existing play, resume, episode, download,
spoiler, credit and ratings services.

Run `bash tests/iosservices/run.sh` to exercise service dispatch order, HTTP and file
callbacks, and disk persistence without starting SDL. Run **iOS IPA** manually from
Actions. A successful build on `main` publishes the unsigned app as **Nightly #<build
number>**. CI omits private integration keys.

## Device acceptance

- Verify Search with slow and fast typing, changing the query while add-ons
  answer, mixed catalog types, empty and failed results, clearing or deleting
  recent entries, paste and Return, keyboard dismissal, and holding a result.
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
- Verify download groups, selection, swipe deletion, pause and retry, stream
  details, offline playback and casting. Open Downloads from a notification.
- Start with and without a saved session. Check sign-in validation, password
  autofill, failed requests, account links and guest access.
- Check Home category jumps, filtering, pagination, row arrangement, and
  restoring the scroll position after opening a title. Exercise spotlight paging,
  recommendation moods, live badges, and rating gestures, undo and completion.
- Open streams from Home, Search, Library and an episode. Check staggered
  addon results, switching tabs, picking a stream, watching state, copying its
  link, handing off to an external player, casting and choosing a download.
- Open collections, actor filmographies and related titles. Verify the resume
  target, collection-wide and individual actions, and titles whose IDs resolve later.
- Check movie and series detail, hold-to-pick streams, episode spoilers, season
  changes, reviews and return to the previous scroll position.

## Settings and iPad sidebar

Settings pages and the iPad sidebar use UIKit tables. Settings uses the existing
store keys, option definitions and action handlers. The sidebar uses the current
Library counts, active profile and cast targets. The foreground loop keeps
pumping services while these native surfaces own the frame. Download capacity,
preview artwork and font loading run off the main thread.

Addon management, external player selection, download deletion confirmation,
log sharing and release notes are Settings routes on the same native stack.
Arrange rows loads preview posters for visible rows through the bounded artwork
queue. The profile and cast flows use native presenters. Check
returning to the same list position after opening those screens.

- On iPad, scroll Settings and the sidebar, resize the window, dismiss the sidebar
  by tapping outside, open each sidebar route and switch profiles with and without
  a PIN. Verify the cast list and the already-connected action.
- Verify saving Settings values from a fresh install and from existing data.
  Check external player choices, the Downloads folder picker and its cancel path,
  Appearance swatches, rearranging Home rows, subtitle fonts and About.

## Visual comparison

Use commit `4a934e156df27e2789c38afb4c0b191940214a26` as the visual reference.
Capture the same profile, title, artwork, appearance settings, device orientation and
window size in both builds. Check iPhone and iPad together with Arabic RTL.

| Surface | Compare |
| --- | --- |
| Navigation and sidebar | Top and bottom placement, selection, Library counts, profile portraits and cast states |
| Home and Library | Spotlight framing, filter pills, poster sizes, sort count, empty and loading states |
| Settings and sign-in | Group spacing, scroll title, field focus, validation and keyboard positions |
| Search and Downloads | Input placement, recent rows, result cards, transfer groups, progress and controls |
| Title, streams and player | Artwork fades, action pills, provider states, seek marks, transport controls and trays |

The packaged icon masks come from the reference SVG assets and their raster rules
in `src/ui/icon.c`. Core Graphics renders the shared profile illustrations into
cached images on a worker queue. PNG and build verification do not establish
visual or performance acceptance on a device.
