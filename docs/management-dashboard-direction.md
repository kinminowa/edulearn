# Management dashboard reference → EduLearn

Visual analysis of the user's [Figma reference](https://www.figma.com/design/opV30y9Q74JInLyH7eaCdj/Management-dashboard--Community-?node-id=0-1), 22 October 2026. This is a proposed design direction; it does not claim that the dashboards have already been redesigned to match it.

## Observed design

The public canvas shows a light, compact sidebar with a selected-page pill and collapse control; a top search/notification/profile bar; a welcome banner with an illustration and subdued gradient; a large central statistics area; a narrow calendar/activity column; and a lower chart/events row. The typography board specifies Poppins in regular, medium and semibold weights.

Its hierarchy works because the banner anchors the page, operational lists sit beneath it, and time-sensitive information has a separate column. Repeated cards, consistent alignment and quiet backgrounds make a dense screen feel organized. These are visual observations from the shared canvas, not exact component or layer measurements.

Claude Code reviewed the written description of these observations and the proposed teacher/admin adaptation using its installed Design Critique skill. Its response is saved in `claude-figma-adaptation-review.md`; Claude did not independently inspect Figma layers or the screenshot in that pass.

## Recommended adaptation

| Reference element | Teacher workspace | Administrator workspace |
|---|---|---|
| Compact sidebar | Existing teaching/class/student routes, grouped, open/close menu | Existing school management, approvals and reports routes |
| Welcome banner | Current class scope, brief greeting, create-classwork action | School/year context, brief greeting, teacher/class management action |
| Project statistics list | Class progress and work awaiting review, with actual student/work counts | Class overview and pending class requests, using real school data |
| Right calendar/activity | Upcoming assignments and recent teacher announcements | Pending approvals and items needing attention; use an actual school calendar only if its data source is implemented |
| Delivery chart | Existing class-performance metrics with a clear time range | Existing performance-by-grade metrics and school reports |
| Events card | Existing upcoming class events or due work | Existing administrative tasks; no invented events |
| Search field | Keep working scoped search; add global search only with real class/student/classwork results | Keep working teacher/class/student search; build a shared search service before exposing a global field |

## Green palette

| Token | Color | Use |
|---|---|---|
| Forest | `#1D5538` | Brand/navigation accents, strong headings |
| Primary green | `#1B6D47` | Primary buttons, selected controls, key progress |
| Sage | `#DEF5E5` | Selected navigation background, quiet banner gradient, icon badges |
| Warm cream | `#FBF7EE` | Page canvas |
| White | `#FFFFFF` | Cards, tables and form surfaces |
| Ink | `#1B2420` | Main text and data |
| Gold | `#FFCE42` | Small brand details and selected highlights |

These colors already exist in EduLearn's shared UI package. Keep blue, purple and amber as restrained semantic accents for information, calendar/report categories and upcoming deadlines. Use ink or forest for text on pale gold; validate contrast before applying a color pairing. Green should guide attention rather than cover every surface.

## Layout rules

- Use the reference's light content surface and tidy rows. Keep the functional collapse behavior already built into EduLearn.
- Keep the existing Plus Jakarta Sans family across both roles, while borrowing the reference's regular/medium/semibold hierarchy. Its Poppins family can be a separate deliberate choice. Preserve readable 14–16 pixel body text rather than copying tiny canvas text.
- Wide content areas: main work column plus a smaller supporting column, with consistent 16–24 pixel spacing. Calculate the breakpoint from available page width after navigation is open.
- Tablet and narrow browser panels: stack the support column below the main tasks; keep navigation in an overlay. Phone: single-column cards, wrapping actions, scrollable tables where necessary.
- Keep the welcome banner compact enough that urgent approvals or review work remain near the top. Use a static illustration or existing licensed asset; avoid decorative motion that slows management tasks.
- Use visible focus styles, selected-page semantics, labelled icon buttons and at least 48-pixel menu controls. Retain reduced-motion behavior.

## Existing rules to preserve

Teacher scope remains limited to owned classes. Admin authorization remains server-checked. Class filters continue to affect the same real data. Official roster names/numbers and stable submission IDs remain authoritative. Assignment grades and game rewards remain separate. Draft grades and private feedback stay private until returned. Design cards must represent actual data, including honest zero/empty/loading/error states.

All visible actions must use working routes or real mutations. The reference's upgrade panel, project/team labels, fictional activity and ornamental percentages have no EduLearn equivalent and should not be copied as functionality.

## Suggested implementation order

1. Restyle the shared shell and shared card/header components with the reference's spacing, surfaces and hierarchy while retaining navigation and account controls.
2. Adapt the teacher home page using its existing class, submission, upcoming-work and announcement providers.
3. Adapt the admin home page using its existing class, request, teacher and performance providers.
4. Verify both roles, filters, responsive layouts, keyboard access, readable contrast and all linked actions against live local data.

This first pass should reuse existing backend behavior. New global search, new event feeds, optional illustrations and more complex interactions should be separately implemented and verified rather than added as placeholders.


## Separate sign-in follow-up

The local administrator sign-in was repaired during this analysis. The error was caused by the browser emulator-routing marker surviving refresh while FlutterFire skipped applying it. The bootstrap correction, its targeted checks, and browser verification are documented in dashboard-navigation.md. This login repair is separate from the proposed Figma visual redesign.


