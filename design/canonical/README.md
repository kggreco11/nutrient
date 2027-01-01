# Nutrient canonical interface

The approved reference is [approved-layouts.jpg](approved-layouts.jpg). The implementation rules live in [the design contract](../../.interface-design/system.md), which must be read before every UI change. This reference defines presentation; native models and logged nutrient snapshots remain authoritative for data.

| Area | Canonical behavior |
|---|---|
| Canvas | Neutral near-white / charcoal; green reserved for the summary, selections and actions |
| Today | Aligned coverage/calorie rings, three independently tappable macro tiles, compact selected date |
| Remaining nutrients | Every assessed shortfall in a native horizontal shelf, visible total, View all |
| Capture | One Log food action opens Talk / Scan / Type; editable meal proposal confirms logging |
| Details | Identity and portion, compact Log/Edit action row, macros, components, nutrient groups |
| Controls | Filled, visibly interactive selectors; 44 pt minimum targets; Dynamic Type reflow |
| Trends | One window selector: 7 days / 4 weeks / 12 months; explicit aggregation and recorded-day basis |
| Library | Preserve All/Food/Meal/Supplement, search, creation and editing; historical diary snapshots independent |
| Settings | Target editing lives here; focused editors, Save/Cancel and visible connection state |
| Navigation | One named destination menu with the same surfaces and control hierarchy |
| Widgets | Small Log food entry; medium Talk / Scan / Type deep links; shared semantic palette |

Run `python3 scripts/check-design-colors.py` to check text/background contrast in both appearances. Build and exercise native fixtures before calling a UI change complete. A static screenshot is not a substitute for working interactions, physical-device testing or an accessibility review.
