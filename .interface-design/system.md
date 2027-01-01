# Nutrient design contract

Canonical direction: the user approved the neutral-canvas refinement and explicitly requested it across every native view, area and widget. The checked-in visual reference is [design/canonical/approved-layouts.jpg](../design/canonical/approved-layouts.jpg), with a [cross-screen summary](../design/canonical/README.md). The local interactive study remains artifacts/design-prototypes/next-pass/refinement-board.html. Browser studies remain references, not production UI.

## Product and character

A nutrition journal for someone logging meals and training toward a weight goal. Exact, calm, practical. Its world is a training journal and food scale: portions, food records, targets, shortfalls and contributions. The paired coverage/calorie rings and food-by-food nutrient detail carry the identity. Let real data provide the visual interest.

## Screen composition

- One clear task per screen. Today prioritizes progress, shortfalls, and correcting/logging food. Order: progress, remaining nutrients, food log, water, full nutrient catalog.
- Today has two aligned rings and three independently tappable macro tiles, each with its amount, unit, target and progress bar. Align the circle centers independently of caption wrapping. Accessibility text uses stacked linear progress instead.
- One named top navigation control exposes Today, Trends, Library and Settings in a compact grouped presentation. Destinations and capture methods are separate. Today has one label-sized Log food launcher; it presents Talk, Scan and Type. Home Screen widgets may expose the three direct actions.
- All assessed shortfalls are available in a horizontal card shelf on Today, deterministically ordered by percent of target, with a visible total and View all. Missing values remain separate. Cards must actually scroll; preview clipping is insufficient. Food entries open detail and an explicit component editor.
- Trends has one history-window control: 7 days, 4 weeks, 12 months. Explicitly label daily values versus weekly/monthly averages. The nutrient/metric selector has a visible filled control surface. Default to a recorded-day average; inspection changes to a dated value. Preserve exact-value access and missing-data semantics.
- A chat proposal is the review surface: inspect and edit components there, select meal/date, then explicitly Confirm & log. Preserve grouping and reusable-meal options through disclosure. Each added feature should reduce the distance from intent to a correctable result.
- A saved recipe shows its portion, compact macro summary, and ingredient grams/calories. Edit mode exposes quantity/unit controls immediately, plus Add, Remove, Save and Cancel. Editing a recipe changes future logs; historical diary snapshots retain their original values.

## Visual system

Typography: Instrument Sans, selected after comparison with Manrope and Public Sans; Inter is the old baseline. Bundle local font files and licenses. Use `NutrientType.font` for semantic Dynamic Type scaling: body/headline 17 pt, secondary 15 pt, title2 22 pt, title 28 pt, largeTitle 34 pt at default size. Weight and spacing establish hierarchy; values use tabular digits. Keep primary content readable, with wrapping and stacking instead of shrinking essential text. Native system control/chrome typography may remain system-provided.

Colors: neutral near-white canvas in light mode and neutral charcoal canvas in dark mode. FieldBackground #FAFAFA / #121315; FieldSurface #F0F1EF / #252729; FieldSoft #E4EFDF / #2B3A2F; FieldControl #E8EAE6 / #34383A. Green is reserved for the progress surface, selected states and actions. FieldInk, FieldSecondary, FieldFern, FieldOchre and FieldError carry semantic roles. Do not wash the entire app green. Quantities remaining use ink. Check both appearances; communicate status in words as well as color.

Spacing: 4 pt base. `FieldSpace`: tight 4, item 8, controls 12, inset 16, section 24. Related content is closer than separate tasks. Minimum control target 44 pt, with comfortable 52–54 pt ingredient/capture rows. Dynamic Type may grow these minimums.

Keep date navigation in place across days. Reserve room for the Today shortcut and reflow based on text size, independent of the selected date. Use FieldChevron for custom direction controls, FieldLink for list destinations and FieldDisclosureStyle for expandable details. Show one indicator per row. Preserve the full row hit area and a 44 pt minimum target for standalone arrows.

Depth: establish groups with surface contrast and spacing rather than chains of divider lines. Filled selectors and tappable tiles visibly identify controls. Rounded controls 12–14 pt, summary and detail surfaces 20–24 pt, record cards 16–18 pt. Keep chrome quiet; use solid fills and purposeful SF Symbols. Meal Log/Edit actions share a compact horizontal row; adapt only when text requires it. Avoid putting every label, metadata line and action into its own vertical section.

## Information density

- Prefer compact, directly labeled graphs and charts for comparisons and changes over time. Let data carry the report; use at most one short takeaway on the initial report view instead of paragraphs restating chart values.
- Reveal exact values, methods, reference explanations and research through selection or disclosure. Keep units, time range, comparison basis and recorded-day counts visible; missing or partial data must remain legible without opening fine print.
- Increase useful information per screen through alignment and clear visual hierarchy, not smaller essential type, extra panels or more simultaneous charts. Provide an accessible exact-value alternative.

## Personal layout preferences

- Group text with spacing, headings and subtle horizontal rules. Never use a decorative vertical accent stripe beside a card or text block.
- Size action buttons to their labels with comfortable padding and at least 44 pt hit targets. Use full-width buttons only when the interaction or layout specifically calls for them; navigation and selectable data rows may use their full row.
- Keep phone report overviews compact; open a selected nutrient's chart in detail instead of stacking large plots. Use plain-language reference labels, with specialist terminology explained in the detail view.

## Nutrition semantics

Target editing belongs only in Settings; daily nutrient and coverage details are read-only. Library preserves All/Food/Meal/Supplement scopes, search, and real creation/editing paths. Daily water uses an explicit volume unit rather than an unspecified glass.

Coverage is a score out of 100: mean of 31 capped nutrient percentages. It is not the fraction of targets met. Display the score and target-completion count separately; explain the scope in coverage details. Macros and calories are separate from the 31 targets.

Unknown/unreported nutrient values remain distinct from zero, genuine shortfall and target met. Partial totals retain their partial marker. Empty/missing days are not zero intake. Period averages disclose their recorded-day denominator; never silently average missing dates into zeros.

## Interaction and motion

Numbers update immediately. Meters use an interruptible approximately 160 ms ease-out, with no artificial delay. Button feedback is short and restrained. Honor Reduce Motion. Keep chart selection local to the plot and guard updates within the same period; avoid redoing parent aggregation for every drag sample.

AI messages remain editable proposals; only explicit confirmation creates diary entries. Loading/error/retry are concrete. Camera and speech use native capture and actual permission/error states. Product copy names actions and data; leave promotional slogans and implementation footnotes out of screens.

## Completion checks for UI work

Build the native target and exercise affected flows with isolated fixtures. Review empty and populated content, light/dark mode, a narrow iPhone and accessibility text. Check safe areas, keyboard, reachable controls, no clipping, useful heading traits, and meaningful VoiceOver labels. Apply heading traits to titles only, rather than adjacent dates/counts. Verify Save/Cancel, quantity conversion, unknown data, and historical recipe preservation when touched. Report any checks not performed; screenshots are evidence, not a claim of full accessibility certification.

## Provenance

Adapted review method: Unslop by Damir Sokolovsky (@heydamir), https://heydamir.design/unslop, CC BY 4.0. Also informed by UI Best Practices and interface-design. The native composition and rules above are the approved Nutrient direction; external example styling does not override them.

## Widget contract

The Home Screen logging widget offers Talk, Scan and Type as direct app entry points using the same neutral surfaces, semantic accents, typography hierarchy and accessible labels. Small layouts may use one Log food entry into the chooser; medium layouts expose all three actions. No camera or microphone starts inside a widget, no private nutrition data or credentials are embedded in URLs, and app confirmation controls diary writes. Widget states must remain legible in light/dark and system-tinted appearances.

## Copy discipline

Every visible line must identify an item, convey a distinct quantity/state, or enable an action. Remove redundant eyebrows, category captions repeated by navigation, ingredient/item counts that do not drive a selection, method subtitles that repeat Talk/Scan/Type, numeric intake/target captions repeated by a gap meter, and duplicate chart denominators. Show serving/weight when it changes the meaning of nutrition; do not echo grams already present in the editable amount. Keep units, dates where needed, partial/unknown markers, actionable errors and accessible control names. Put calculation explanations behind disclosure. Use the native destination menu; browser references use a conventional single-column list without an extra heading or tile grid.
