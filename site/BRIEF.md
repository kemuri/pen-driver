# wdrive landing page: shared brief

Every option is one self-contained page for the same product, built from this brief.

## Product

wdrive is a free, open source, native macOS driver and companion app for Wacom and XP-Pen pen
tablets. It replaces heavy vendor drivers and OpenTabletDriver, whose cursor lags under load.
The name is always lowercase: wdrive.

Audience: people who use a pen tablet on a Mac. Digital artists, and osu! players and others who
use a pen as their pointer, and who are tired of bloated or laggy drivers.

The page's job: make them want it and download it.

Three messages the owner wants on every option:
1. All the features, none of the bloat.
2. Open source.
3. Blazing fast, native, modern driver and companion app.

## Links

- Download: https://github.com/kemuri/pen-driver/releases/latest  (label: "Download for Mac")
- Source:   https://github.com/kemuri/pen-driver  (label mentions GitHub)
- Requirements line: macOS 15 or later. Apple silicon and Intel. Free.

## True facts you can use (do not invent others)

Speed and how it works
- Written in Swift. Native SwiftUI, AppKit and Metal. No Electron, no background services,
  no kernel extension, no account, no telemetry.
- One real-time thread reads each pen report from the tablet, decodes it, and moves the pointer
  in the same step. No queues or thread hops, so a busy Mac doesn't add lag.
- Reads the tablet's own HID report descriptor, so there are no per-model tables.
- Lives in the menu bar (the icon can be hidden). One small settings window.
- Signed with a Developer ID and notarized by Apple.

Features
- Mapping: map the tablet to the main display, any one display, or all displays. A live preview
  shows the tablet, its active area, the displays inside it and the pen's position.
- Arrange displays for the tablet without touching the macOS arrangement.
- Keep proportions: the active area takes the screens' shape so circles stay round. Or fill the
  tablet, or draw a custom area by dragging its edges and corners.
- Tap stability (click guard): after touchdown the pointer holds still until the pen clearly
  moves, measured in millimetres on the tablet (0 to 0.6 mm), so taps don't become tiny drags and
  double-clicks land.
- Screen edges: past the edge of the area the pointer rests on the screen edge, so a hidden Dock
  and hot corners work as with a mouse.
- Tip feel: how hard to press before it clicks.
- Pen buttons and eraser are mappable. Left-handed mode turns the tablet around.
- Modifier keys (⌘-click, ⇧-click, ⌥-drag) work, read from the keyboard itself.
- Mouse mode or tablet mode. Tablet mode adds pressure (8192 levels on an Intuos Pro) and tilt
  for drawing apps, and reports the eraser end.
- Imports existing OpenTabletDriver settings on first run.
- The preview is a live dot grid (or a contour-line terrain) that reacts to the pen: a bump
  follows the pointer, pressing raises a hill that grows with pressure and fades. Space opens it
  full screen on every display. It's tunable. It only runs while the window is in front.
- Light and dark appearance.

Honesty rules
- Developed and tested on a Wacom Intuos Pro M. XP-Pen support follows the standard and is not
  yet tested on hardware. If you mention XP-Pen, don't claim it's proven.
- No latency numbers, benchmarks, user counts, awards, press quotes, testimonials, star counts,
  prices other than free, or a licence name. None of these exist. Don't fake them, and don't
  add placeholder versions of them.
- Don't name or disparage specific vendors' drivers beyond the fact above about OpenTabletDriver.

## Look

The app's own look is the brand. Screenshots are in `site/assets/` (look at them first):
`app-mapping-dark.png`, `app-mapping-light.png`, `app-settings-dark.png`,
`app-settings-light.png`, `app-tuning-dark.png` (each 728 px wide, 2x, transparent rounded
window corners), and `icon.png` (512 px app icon).

- Night (default): paper `#0F0C07` (a warm near-black), ink `#DCD8D2`, accent yellow `#FFCD28`.
- Day: paper `#F5F2EC`, ink `#26221C`, accent `#E39A00`.
- Yellow is used sparingly in the app: it is the pen. One yellow dot on a field of quiet dots.
- The dot grid: small dots about 7 px apart, every fifth dot bigger and brighter, on the paper
  colour. Near the pointer the dots rise into a soft bump, grow, brighten and tint yellow.
  Pressing raises a taller hill that fades over a couple of seconds. Build this as a real
  interactive canvas, not a static background image. It must stay cheap: draw only while
  something moves, cap device pixel ratio at 2, pause when off screen, and respect
  `prefers-reduced-motion`.
- The app's type is the system font (SF Pro) with SF Mono for numbers. You may choose other
  typefaces if your direction calls for it (Google Fonts by link is fine, with good fallbacks).

## Requirements

- One file: `index.html` in your option's folder, with inline CSS and JS. No build step, no
  frameworks, no external JS. Reference shared images as `../../assets/<name>`.
- Starts in dark mode. Include a light/dark toggle that switches to the day palette and
  remembers the choice; the canvas must follow it.
- Shows the features, has a clear download button near the top and again near the end, and a
  link to the GitHub repo.
- Responsive from 390 px to 1600 px wide. Visible keyboard focus. Real, final copy: no lorem
  ipsum, no "TODO".
- Inspiration, in order of influence, to learn from and not copy: flighty.com (product shown
  through live-state UI cards), tryklack.com and tryalcove.com (one big interactive hero,
  stacked two-line feature headlines, almost no body copy, "Psst… it's interactive" hints),
  three.tools (confident developer tone, founder note, plain FAQ), tuple.app (playful
  self-aware copy, keycaps, alternating rows), campsite.com (calm heading-then-mockup rhythm,
  memo), offloop.org (UI fragments as demos, "X, not Y" lines).
- Read and follow the design skill at `~/.agents/skills/frontend-design/SKILL.md` before
  designing. Its warnings about templated looks apply. Note that a near-black page with one
  bright accent is this brand's given palette, so earn distinctiveness through layout, type,
  interaction and copy instead.

## Check your work

Take screenshots with headless Chrome and look at them, at desktop and phone widths, fix what
looks wrong, and repeat until it holds up:

    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu \
      --hide-scrollbars --window-size=1440,4000 --screenshot=/tmp/<option>-desktop.png \
      "file:///Users/kemuri/code/wdrive/site/options/<option>/index.html"

Use `--window-size=390,6000` for the phone. Write only inside your own option folder. Do not
touch git, the app sources, or other options.
