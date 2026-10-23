# Teacher and admin navigation

The permanent sidebar is replaced with one shared, responsive navigation component in `edulearn_ui`. Both dashboards use the existing green, gold and cream design tokens.

## Behavior

- A menu button remains available in the top bar, with the current workspace and section.
- On wide screens (1100 logical pixels and above), the button opens or completely hides the sidebar. The preference is remembered in browser storage, separately for each role and signed-in user. A fresh workspace starts closed.
- Below 1100 pixels, the menu opens an overlay drawer so forms keep the full page width. Close it using the close button, Escape, outside click, or by choosing a destination. Mobile drawer state is not saved.
- The page occupies the same element slot across toggles and responsive changes. This preserves unsaved form input and avoids rebuilding the route solely to show navigation.
- Hidden sidebar controls are removed, so keyboard focus cannot land on invisible menu items. The menu announces its expanded state. Drawer dismissal returns focus to the menu button. Animations respect reduced-motion settings.
- Teacher unread messages and administrator pending-request counts remain visible on the closed menu button.
- Related destinations are grouped under plain-language headings; all existing URLs and destination labels remain available.

## Skills and Claude review

The installed Claude Design System, Accessibility Review and UX Copy skills were read and applied to this component. Claude Code also reviewed the proposal with the same skill texts; its actual response is preserved in `claude-navigation-skills-review.md`.

Applied recommendations include shared behavior/tokens, keeping forms intact, an overlay at tablet widths, per-user preferences, visible keyboard focus, understandable menu labels and retained unread counts. This is a focused navigation revision, not a claim of a complete WCAG audit of every dashboard page.

## Component

`DashboardShell` takes a workspace label, section label, preference key, badge count, navigation builder and page child. It owns responsive layout, desktop preference, drawer dismissal and the toggle. Teacher and admin sidebars retain their existing routes, active state, account menus and badges.

Menu controls have at least 48-pixel targets. The desktop animation lasts 180 ms, or zero with reduced motion. If browser storage is blocked, navigation still works for the current session.

## Verification

Three shared widget scenarios cover toggles and route updates preserving unsaved text, responsive drawer behavior with Escape/navigation dismissal, and restored preferences separated by workspace. The existing 28 teacher tests and 10 administrator tests passed. Browser visual verification and final web build status are recorded alongside the completed build checks.

Both rebuilt Flutter websites passed their debug web builds and their local HTTP endpoints returned 200. The in-app browser opened the administrator sign-in page, but the demo login returned a generic “Error”, so an authenticated browser walkthrough was not completed. This revision does not change the authentication code. The navigation interactions above were verified in Flutter widget tests, not claimed as a completed browser walkthrough or screen-reader audit.

Follow-up: teacher sign-in and drawer open/close were subsequently verified in the actual browser. The administrator error was traced to FlutterFire 6.3.0's debug emulator-origin cache: its refresh restoration checks `localhost`, while `useAuthEmulator` can skip reconfiguration when the cached origin matches on `127.0.0.1`. A narrowly scoped HTML bootstrap fix removes only that stale routing marker before initialization, preserving authentication credentials and all unrelated storage. The same fix is included in all three app HTML sources and current web builds. The administrator demo login then succeeded. The admin placeholder key was also changed to a syntax-valid dummy key, and failed sign-in now includes an error code instead of an unexplained “Error”. No live credentials or production deployment were introduced.

`node tools/test-emulator-bootstrap.cjs` verifies all three HTML sources: only the expected loopback marker is removed; credential storage and other routing origins remain untouched; blocked storage is tolerated.

The teacher/admin startup code also reapplies this correction before `Firebase.initializeApp` in demo/emulator mode, through the shared `prepareLocalAuthEmulator` conditional web helper. This makes routing setup independent of cached HTML. The native implementation is a no-op, and live-project initialization does not call it. Browser demo administrator sign-in was verified after this application-level correction. Refresh persistence is not claimed as verified in the in-app browser.

