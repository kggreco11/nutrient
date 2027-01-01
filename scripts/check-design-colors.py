#!/usr/bin/env python3
import json
from pathlib import Path

ASSETS = Path(__file__).resolve().parents[1] / 'ios/App/App/Assets.xcassets'

def colors(name):
    entries = json.loads((ASSETS / f'{name}.colorset/Contents.json').read_text())['colors']
    return {
        'dark' if entry.get('appearances') else 'light': tuple(
            float(entry['color']['components'][channel]) for channel in ('red', 'green', 'blue')
        )
        for entry in entries
    }

def luminance(rgb):
    return sum(weight * (value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4)
               for weight, value in zip((0.2126, 0.7152, 0.0722), rgb))

def contrast(foreground, background):
    values = sorted((luminance(foreground), luminance(background)))
    return (values[1] + 0.05) / (values[0] + 0.05)

failures = []
for appearance in ('light', 'dark'):
    for foreground in ('FieldInk', 'FieldSecondary'):
        for background in ('FieldBackground', 'FieldSurface', 'FieldSoft', 'FieldControl'):
            ratio = contrast(colors(foreground)[appearance], colors(background)[appearance])
            if ratio < 4.5:
                failures.append(f'{appearance}: {foreground} on {background}: {ratio:.2f}:1')
    on_accent = contrast(colors('FieldBackground')[appearance], colors('FieldFern')[appearance])
    if on_accent < 4.5:
        failures.append(f'{appearance}: FieldBackground on FieldFern: {on_accent:.2f}:1')
if failures:
    raise SystemExit('\n'.join(failures))
print('Passed 34 text/background contrast checks across light and dark assets (minimum 4.5:1).')
