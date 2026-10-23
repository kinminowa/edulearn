# EduLearn navigation shell review

**Verdict:** The plan is solid and stays within scope. Most of the risk is in Flutter implementation details and a few behaviours the spec doesn't define yet. Settle the items below before you build.

## Decisions the spec still needs

1. **Medium widths (768–1199):** Say whether opening the sidebar pushes the content or overlays it. A 232px push at 800px leaves about 570px for forms. I recommend an overlay with a barrier, the same as on small screens. In that case Escape and barrier dismissal apply there too.
2. **Where the saved preference applies:** Apply the saved open/closed choice only at ≥1200. At medium widths, always start closed. If you don't define this, a teacher who closes the sidebar on a laptop could get an odd state on a projector.
3. **Resizing across breakpoints:** If the overlay is open and the window grows past 1200, close the overlay and apply the saved desktop preference. Don't animate this change, so nothing flashes.
4. **Preference key:** Key it by role and user ID, not only role. School computers are often shared between staff.
5. **First paint:** Load preferences before the shell's first frame, or default to closed. Otherwise the sidebar jumps when the saved value arrives.

## Flutter pitfalls

- **Losing page state:** Switching between a `Drawer` and a `Row` at a breakpoint rebuilds the page and wipes forms and scroll position. Use one fixed structure, such as a `Stack` or `Row` where the body always sits in the same slot, and only change how the sidebar is shown. Use `ShellRoute` or `StatefulShellRoute` so the shell survives route changes.
- **Width animation isn't hiding:** Shrinking the sidebar to 0 width with `AnimatedContainer` leaves its children focusable. When closed, wrap it in `ExcludeFocus` and `ExcludeSemantics` and use `Offstage` or `Visibility(maintainState: true)`, so the sidebar's own scroll position survives.
- **Focus handling:**
  - When the overlay opens, move focus to the first nav item and keep it inside the overlay.
  - When it closes, return focus to the menu button.
  - On desktop, the sidebar is not modal: no focus trap, and Escape should do nothing.
- **Reduced motion:** Check `MediaQuery.disableAnimations` and use a zero duration.

## Accessibility (WCAG 2.1 AA)

- **Contrast:** Check gold on green and cream on green for labels, badges and group headings: 4.5:1 for text, 3:1 for icons and focus rings. Don't use low-opacity cream for headings.
- **Active page:** Show it with more than colour, e.g. a gold left bar plus heavier text, and mark it as selected for screen readers.
- **Focus ring:** Make it visible on green, e.g. a 2px cream or gold outline with an offset.
- **Menu button:**
  - Tooltip and label: "Open navigation" or "Close navigation", plus the expanded state.
  - The sidebar itself is labelled "Main navigation".
- **Skip link:** Add a "Skip to main content" link as the first focusable item. Flutter web users who tab through a 10-item sidebar will need it.
- **Text scaling:** At 200%, labels should wrap, not clip. Treat 56px as the top bar's minimum height, not a fixed height.

## Unread badges when the sidebar is closed

This is the biggest gap in the spec. Closing the sidebar hides unread counts, so teachers miss submissions. Put a total badge on the menu button and include it in the label, e.g. "Open navigation, 3 unread". It's a small change.

## Readability wins

- **Top bar label:** Take it from the same route-to-label map the sidebar uses, so the two never drift. On detail routes, show the section and the item ("Classes › Grade 7A"). Use the same text for the browser tab title.
- **Branding:** Put the logo or "EduLearn" in the top bar so the brand is still visible when the sidebar is closed.
- **Group headings:**
  - Make them plain text marked as headers, not focusable, and not collapsible. Collapsing adds clicks and hides items.
  - Use small caps-style text with letter spacing and more space above than below.
  - Aim for 3–6 items per group.
- **Long labels:** At 232px, show the full label in a tooltip when it gets cut off. Also check whether the label itself could be shorter.

## Wording of the group names

- **Teacher:** "Teaching" and "Learning" overlap; it won't be clear where Lessons or Assignments go. Clearer set:
  - **Teaching** (lessons, assignments, grading)
  - **Classes & students**
  - **Reports**
  - Drop "Learning" unless it means something specific, like a resource library.
- **Admin:**
  - "School management" works.
  - "Review" is vague; use "Approvals" or "Content review", whichever matches what the items actually are.
- **Test:** if you can't place an item quickly, the groups are wrong. Fix the groups rather than renaming routes.
- Use the same name for the same thing everywhere: sidebar label, top bar label and tab title.

## Out of scope, worth noting

Browser back with the overlay open should probably close the overlay first. Test this with real teachers before committing to it.
