# Organize a Blender world by ownership

Start with one scene for a throwaway prototype. Split when pieces need their own owner, independent revision, reuse, or load policy. Do not put an entire editable open world, master rigs, vehicles and all compositions into one .blend.

| Authoring unit | Owns | Does not own |
| --- | --- | --- |
| Asset library | One versioned collection per building kit, reusable prop, vehicle, rig/outfit, material family or animation set. Author metric units, intentional origin/pivot, UVs, named slots and suitable collision/LOD sources. | World placement, mission state, material overrides for an entire district. |
| Cell or interior file | Tile origin, local placement of referenced collections, terrain seams, cutouts and oriented portal/spawn/nav markers. Separate detachable interiors when the intended route benefits. | Copies of master geometry or authoritative game logic. |
| Small overview or layout file | Orientation, landmarks, coarse proxy volumes, boundaries, travel and design review. | Loading every full-detail cell or being the runtime world. |

Use Asset Browser and relative library links for shared collections; instance
rather than duplicate unchanged geometry. Give an editable exception a bounded
library override only when it is actually resyncable. Use append/local copies
for deliberately independent variants, not for routine placement. Record source
library revisions and linked dependencies. A local .blend and a cell manifest
may both describe layout, but choose one authoritative placement source and
generate or verify the other. Never derive stable IDs from Blender object names,
binary file paths, display labels or array position.

Before expanding, place the same authored storefront in two cell compositions.
Change a visible feature on the source collection. Reopen both compositions
from a new background process and verify they resolve the same edit and retain
different cell transforms. Export and verify the same change in the packaged
player; library refresh in Blender alone is not runtime proof. A straight road
and one tricky entrance can reveal seam, pivot and scale errors before a full
district is authored.

Cell dimensions are a hypothesis, not a studio standard: choose using asset
density, route speed, boundary overlap, import and I/O latency, and editor
ownership. Set separate activation policies when required for visuals, collision,
navigation, interior state, audio and background simulation. When moved to a
fresh directory, the source package must either resolve all reviewed relative
dependencies or fail with an actionable report, without relying on a user's
original machine.

Sources: [Blender asset libraries](https://docs.blender.org/manual/en/5.3/editors/preferences/asset_libraries.html), [library overrides](https://docs.blender.org/manual/en/latest/files/linked_libraries/library_overrides.html), and [Asset Browser](https://docs.blender.org/manual/en/5.3/editors/asset_browser.html).
