# EduFlow responsive component behavior

This is the local frontend contract, not a claim of device or release certification.
One shared responsive policy lives in `lib/core/responsive_layout.dart`.
Use logical pixels, MediaQuery for window decisions, and LayoutBuilder for
component decisions. Recompute on resize, orientation, text scale and safe-area
changes. Do not infer a component's available width from the whole device.

| Component | Mobile (<600) | Tablet (600–899) | Desktop (≥900) |
|---|---|---|---|
| Root navigation | Full-width 64dp header, drawer and 5-item floating dock | Same compact shell, shorter screen still scrollable | Persistent expanded rail from Dashboard onward; 56dp header begins after rail and spans right workspace; no phone dock |
| Sidebar | Overlay drawer; close after selection | Same drawer | 232dp or 248dp on wider windows, 64dp only after explicit collapse; round divider control; route selection never hides/rebuilds into drawer |
| Working body | Fill available safe width with component padding | Fill available width; reflow columns within local constraints | Center inside available space after rail and 20dp gutters; cap body at 1600 logical pixels, including 1920/2560 and larger; header remains full right workspace |
| Search | First list control, expandable or initially open; clear only after entry | Same; inline filters when they actually fit | Header search opens towards left; directory toolbars expose labeled actions when local width ≥620 and text fits |
| Filters & tabs | Compact pill filters; wrap / horizontally scroll true distinct tabs | Intrinsic width, wrap when needed | Intrinsic width with caps (no stretched “All classes”); same selected/hover states |
| Directory cards | Name, minimum useful context, right-side action menu; single column | Add columns only if each readable | 1–4 columns only when actual remaining content fits; faculty up to 2; sparse initial row fills from leading edge; after at least one complete row, center any incomplete subsequent row, no blanket fixed widths |
| Pagination | After final record; range/Rows then navigation aligned right | Same footer, inline when ≥550 and normal text | Same final scrolling footer; range left, page-size and prev/current/jump/next right; never before records. No duplicate top pager |
| Detail screen | Read-only by default, one back affordance, stacked facts | Group facts if space; independent content width from header | Readable centered detail content; aligned labels/values and right actions. Full right-workspace header surface, no stretched buttons |
| Edit/Add forms | Protected sheet <640; keyboard-safe scroll; pinned Cancel/Save; required red asterisk and per-field inline checks, untouched fields stay neutral until submit | Centered dialog ≥640; constrained to 640 max, 10dp radius; keyboard-safe | Same centered bounded dialog; no grab handle; intrinsic actions right-aligned, primary Save, destructive red; no draft loss on resizing |
| Select & calendar | Bottom chooser <640; searchable long lists; direct month/year and disabled invalid dates | Center chooser ≥640, same state/input contracts | Bounded chooser; direct year grid and search independent of window width; no raw IDs |
| Toggle, input & validation | Shared custom components, independent focus; no automatic keyboard reopen | Same | Same; keyboard Tab and visible focus; no giant stretched controls |
| FAB & scroll | Visible add action; compacts on user scroll; final rows scroll above FAB/dock | Same, no background shelf | Bound to content (not screen edge); compact on scroll; all footer controls remain reachable |
| Charts/calendars/timetable | Local constraints; scroll only deliberate dense grid; no fabricated values | Reflow based on actual space | Bounded data regions, grid when meaningful, true categories use labels; no horizontal data progress bars: radial score ticks and compact dot matrices; keep actual operation loading progress |
| Loading/motion | Preserve data while refreshing; no blocking unnecessary animation | Same | Same, shared identity transitions and reduced-motion support; no animation on every frame of scrolling |
| Errors/empty/loading | Explicit retry/empty, no fake content or controls | Same | Same; permissions and routes unaffected |

## Implemented shared layout formulas

`columns = ((availableWidth + gap) / (minimumCardWidth + gap)).floor().clamp(1, maxColumns)`

`cardWidth = (availableWidth - gap * (columns - 1)) / columns`

Use `EduFlowResponsive.directoryColumns` and `directoryCardWidth`. Available
width is the measured container, not screen width. At larger text scale, a
single column is preferable. Use semantic tables and schedule cells rather
than applying directory-card columns indiscriminately.

## QA gates

- 320, 360, 390, 430, 600, 640, 768, 899, 900, 1024, 1280, 1440, 1920,
  2560 logical px; portrait/landscape, light/dark, reduced motion, 1.3× text.
- Root Home→Students→nested detail→Home keeps the desktop rail, header spans the right workspace,
  and tablet/mobile resizing retains data, filters, selection and page.
- At every list page footer, verify prev/current/direct jump/next, last page,
  rows per page, search reset, scroll reachability and no FAB overlap.
- Exercise actions/forms/selectors/calendar, mandatory/mismatch/invalid
  input, keyboard close, cancellation/dirty draft, auth and permissions.
- Browser manual verification complements widget tests; both are required.
  Native signing/store/device checks and real backend behavior remain separate.
- Keep all changes local; no commit, push, hosted deployment without explicit
  user approval.

Validation scope: Form-level eager onUserInteraction validates *every* registered field; do not use it. Form-level onUnfocus validates only the field losing focus; individual fields can also validate their own edits. Explicit FormState.validate remains the submit gate. Do not turn required fields red simply because the user picked another field.

Persistent shell: the authenticated child Navigator is reparented between compact and desktop layouts. Desktop sidebar is outside it; nested detail screens replace only the right workspace. Mobile still uses full-screen detail routes. The real Navigator stack handles Back and guarded drafts, while the authenticated outer scope resets both stacks on sign-out.

Event/holiday cover cards: when an authorized cover URL is returned, show image, type and publication badges, date/location, and the existing actions. Without a cover, retain compact record card. The preview fixture includes one explicitly labeled sample cover; real image upload is not assumed because current SchoolEvent schema has no image field or upload endpoint. People directories remain compact lists; both profile screens share the identity banner.
