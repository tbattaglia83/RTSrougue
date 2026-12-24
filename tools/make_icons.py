"""Writes the item icons (white glyphs on transparent; the HUD adds the rarity colour)."""
import os
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "icons")
F = 'fill="#fff"'
S = 'fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"'
I = {
"hollow_rounds": f'<path {F} d="M24 54V28q0-14 8-20 8 6 8 20v26z"/><path stroke="#0008" stroke-width="3" d="M24 44h16"/>',
"caffeine": f'<path {F} d="M14 24h28v20q0 10-10 10h-8q-10 0-10-10z"/><path {S} d="M42 28h6q4 0 4 6t-4 6h-6M22 16q-3-4 0-8M32 16q-3-4 0-8"/>',
"servo_boots": f'<path {F} d="M20 8h16v24l16 10v10H16V40z"/><path {S} d="M8 20h6M6 30h6"/>',
"titan_picks": f'<path {S} d="M16 54L42 22"/><path {F} d="M22 10q22-4 34 26-12-14-22-14z"/>',
"dressing": f'<path {F} d="M25 10h14v15h15v14H39v15H25V39H10V25h15z"/>',
"plating": f'<path {F} d="M32 6l22 8v18q0 18-22 26Q10 50 10 32V14z"/><path stroke="#0008" stroke-width="4" fill="none" d="M20 26h24M20 36h24"/>',
"lucky_coin": f'<path {F} fill-rule="evenodd" d="M32 7a25 25 0 1 0 0 50 25 25 0 1 0 0-50zM32 17l4 10 11 1-8 7 2 11-9-6-9 6 2-11-8-7 11-1z"/>',
"credits": f'<path {F} fill-rule="evenodd" d="M32 4a28 28 0 1 0 0 56 28 28 0 1 0 0-56zM28 11h8v5h8v8H26v4h18v20h-8v5h-8v-5h-8v-8h18v-4H20V16h8z"/>',
"todo": f'<circle cx="32" cy="32" r="20" fill="none" stroke="#fff" stroke-width="6"/>',
"done": f'<path fill="none" stroke="#fff" stroke-width="9" stroke-linecap="round" stroke-linejoin="round" d="M10 34l15 15 29-33"/>',
"turbine": f'<g {F}><circle cx="32" cy="32" r="6"/><path d="M32 24q-10-8-2-18 14 4 8 18zM40 32q8-10 18-2-4 14-18 8zM32 40q10 8 2 18-14-4-8-18zM24 32q-8 10-18 2 4-14 18-8z"/></g>',
"gyro_mount": f'<path {F} d="M14 54h36l-8-12H22z"/><circle cx="30" cy="30" r="12" {F}/><path {S} d="M34 28L56 16"/>',
"scope": f'<circle cx="32" cy="32" r="17" {S}/><path {S} d="M32 6v14M32 44v14M6 32h14M44 32h14"/><circle cx="32" cy="32" r="3" {F}/>',
"arc_coil": f'<path {F} d="M36 4L12 36h16l-6 24 28-34H33z"/>',
"cluster": f'<g {F}><circle cx="32" cy="20" r="12"/><circle cx="15" cy="46" r="8"/><circle cx="49" cy="46" r="8"/><circle cx="32" cy="52" r="6"/></g>',
"afterburner": f'<path {F} d="M32 4q4 14 14 22t2 24q-6 10-16 10T16 50q-6-14 4-22 2 6 6 6 0-16 6-30z"/><path fill="#0007" d="M32 38q8 8 0 18-8-10 0-18z"/>',
"emitter": f'<path {F} d="M32 54Q8 38 12 22q8-14 20 0 12-14 20 0 4 16-20 32z"/><path stroke="#0009" stroke-width="4" fill="none" d="M16 34h10l4-8 5 14 4-6h9"/>',
"capacitor": f'<path {F} d="M14 16h36v36H14zM24 8h16v8H24z"/><path fill="#000a" d="M36 20L24 36h7l-3 12 12-16h-7z"/>',
"volatile": f'<path {F} d="M32 3l6 16 15-8-7 15 15 6-15 6 7 15-15-8-6 16-6-16-15 8 7-15-15-6 15-6-7-15 15 8z"/>',
"leech": f'<path {F} d="M32 5q20 26 20 36 0 18-20 18T12 41Q12 31 32 5z"/><path stroke="#0008" stroke-width="4" fill="none" d="M22 42q2 8 10 9"/>',
"second_wind": f'<path {S} d="M50 22A21 21 0 1 0 53 36"/><path {F} d="M56 8v20H36z"/><path {F} d="M32 22l10 12H36v10h-8V34h-6z"/>',
"twin_barrels": f'<g {F}><rect x="8" y="16" width="48" height="11" rx="3"/><rect x="8" y="35" width="48" height="11" rx="3"/><rect x="8" y="12" width="12" height="40" rx="3"/></g>',
"orbital": f'<path {F} d="M26 4h12v12H26zM8 6h14v8H8zM42 6h14v8H42z"/><path {S} d="M32 20v26"/><path {F} d="M20 42h24L32 60z"/>',
"gyro_treads": f'<rect x="5" y="20" width="54" height="26" rx="13" {S}/><g {F}><circle cx="18" cy="33" r="6"/><circle cx="32" cy="33" r="6"/><circle cx="46" cy="33" r="6"/></g>',
"contagion": f'<circle cx="32" cy="32" r="8" {F}/><path {S} d="M20 20a17 17 0 0 0 0 24M44 20a17 17 0 0 1 0 24M12 12a28 28 0 0 0 0 40M52 12a28 28 0 0 1 0 40"/>',
"chitin": f'<path {F} d="M32 4l24 14v28L32 60 8 46V18z"/><path stroke="#0008" stroke-width="4" fill="none" d="M32 4v28L8 46M32 32l24 14"/>',
"adrenal": f'<path {S} d="M8 18l14 14L8 46M26 18l14 14-14 14M44 18l14 14-14 14"/>',
"mandibles": f'<path {F} d="M28 6Q0 24 26 58q-6-20 4-30zM36 6q28 18 2 52 6-20-4-30z"/>',
"hide": f'<path {F} d="M10 14l12 6 10-14 10 14 12-6-4 28-18 16-18-16z"/>',
"swarm": f'<g {F}><circle cx="32" cy="14" r="8"/><circle cx="14" cy="26" r="7"/><circle cx="50" cy="26" r="7"/><circle cx="22" cy="46" r="8"/><circle cx="42" cy="46" r="8"/><circle cx="32" cy="31" r="6"/></g>',
"glands": f'<path {F} d="M24 4q14 20 14 28 0 13-14 13T10 32Q10 24 24 4zM46 30q9 13 9 19 0 9-9 9t-9-9q0-6 9-19z"/>',
"regrowth": f'<path {F} d="M54 8Q12 6 12 36q0 8 4 12Q24 26 42 20 26 32 20 52q34 4 34-44z"/>',
"fury": f'<path {F} d="M4 32Q32 4 60 32 32 60 4 32z"/><path fill="#000b" d="M32 18q8 14 0 28-8-14 0-28z"/>',
"broodcore": f'<path {F} d="M32 6q24 0 24 24 0 12-8 16v10H16V46q-8-4-8-16Q8 6 32 6z"/><g fill="#000b"><circle cx="22" cy="30" r="6"/><circle cx="42" cy="30" r="6"/><path d="M32 38l4 7h-8z"/></g>',
"ore": f'<path {F} d="M32 4l12 18-6 36H26L20 22zM12 28l8 8v20h-8L6 40zM52 28l-8 8v20h8l6-16z"/>',
"flux": f'<path {F} d="M22 8h20v6l-3 3v12l15 24q2 6-4 6H14q-6 0-4-6l15-24V17l-3-3z"/><circle cx="28" cy="48" r="4" fill="#0008"/><circle cx="38" cy="43" r="3" fill="#0008"/>',
"supply": f'<path {F} d="M32 6L6 28h8v28h14V40h8v16h14V28h8z"/>',
"attack": f'<path {S} d="M12 52L48 12M48 12v12M48 12H36M52 52L34 34M24 24L16 14"/>',
"stop": f'<rect x="14" y="14" width="36" height="36" rx="5" {F}/>',
"hold": f'<path {F} d="M32 6l22 8v18q0 18-22 26Q10 50 10 32V14z"/>',
"cancel": f'<path {S} d="M16 16l32 32M48 16L16 48"/>',
"overdrive": f'<path {S} d="M10 14l18 18-18 18M32 14l18 18-18 18"/>',
"pulse": f'<circle cx="32" cy="32" r="8" {F}/><circle cx="32" cy="32" r="17" {S}/><circle cx="32" cy="32" r="26" {S} stroke-opacity=".5"/>',
"siege": f'<path {F} d="M8 52h48l-8-12H16zM18 36h22V24H18z"/><path {S} d="M38 26L58 10"/>',
"barrage": f'<path {S} d="M10 54L24 40M26 58L40 44M8 36L20 24"/><path {F} d="M20 44l16-20 4 4zM36 48l18-22 4 6zM18 28L32 8l6 4z"/>',
}
os.makedirs(OUT, exist_ok=True)
for k, v in I.items():
    open(os.path.join(OUT, k + ".svg"), "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">{v}</svg>\n')
open(os.path.join(OUT, "app.svg"), "w").write('<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128"><rect width="128" height="128" rx="24" fill="#101725"/><path fill="#ff8a2b" d="M64 14l34 20v38L64 92 30 72V34z"/><path fill="#101725" d="M64 32l18 11v20L64 74 46 63V43z"/><circle cx="64" cy="53" r="9" fill="#ff4fb0"/><path fill="#6ff2ff" d="M42 88l8 5-4 22zM86 88l-8 5 4 22zM58 98h12l-6 22z"/></svg>\n')
print(len(I) + 1, "icons")
