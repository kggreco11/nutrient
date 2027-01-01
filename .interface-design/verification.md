# Canonical native implementation verification

| Check | Result |
|---|---|
| ARM64 iPhone Simulator app plus embedded widget extension | Built successfully |
| Signed iPhone build | Built successfully and passed code signature verification |
| Model regression suite | Passed, including recipe snapshots, entry edits, conversions, sparse trends and persistence |
| Ingredient-level diary edit | New snapshot keeps entry identity; preserves recipe and other logged copies; invalid edits rejected; failed writes rolled back |
| Widget URL boundary | Chooser/Talk/Scan/Type accepted; invalid hosts, paths, credentials, queries and fragments rejected; stale/repeated consumption checked |
| Semantic palette text contrast | 34 light/dark text/background pairs pass 4.5:1 threshold |
| Native visual fixtures | Today light/dark, Settings, Trends, composite entry editor, empty day at accessibility-large inspected |
| Accessibility layout | Empty Today uses linear summaries and stacked controls at accessibility-large; VoiceOver gestures not exercised |
| Physical phone / widget gallery | Installed and launched on iPhone. Widget gallery and system tint remain unverified |
| Widget end-to-end tap | URL registered with iOS; simulator presented Open in Nutrient confirmation; actual widget tap remains a device check |
| Speech / camera | Real capture implementations retained; physical capture and interruption ergonomics not exercised in this pass |
| Narrow iPhone | Not separately exercised in this pass |

Run `bash scripts/test-native-models.sh` with an isolated simulator booted and `python3 scripts/check-design-colors.py` for repeatable checks. App fixtures use `--design-fixture populated --design-screen today`; supported screens include settings, connection, custom-food, capture, logged-food, entry-editor, saved-meal, edit-meal, library, trends and talk. Fixtures use temporary storage rather than the personal diary.

The approved visual direction is [the canonical reference](../design/canonical/README.md). Native captures from this pass live locally under `artifacts/native-canonical/`.

## Preserved functional limits

Water remains the existing glass-count model; this pass does not silently reinterpret old records as fluid ounces. Assistant connection checks the private site’s `/api/status` endpoint and verifies Keychain storage. Run `bash scripts/test-native-connection.sh` for rejection, replacement and relaunch checks with a simulated service.
