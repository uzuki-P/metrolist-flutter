# Windows screen comparison for 14.2.49+50

The goal is to match v14 across the desktop screens. These are partial results from the Windows 11 guest on Fri, 18 Dec 2026. All three measured surfaces still differ.

With Pillow installed, run `python3 docs/audit/screens49/compare.py`. Each pair uses the same 968 by 620 area starting at the content panel origin, at 100% display scaling. Original desktop coordinates start at (204, 72) and Flutter at (111, 89). The crops exclude the native title bar and navigation rail. Any change in an RGB channel counts.

| Panel | Original | Flutter | Different pixels out of 600,160 | Visible differences |
| --- | --- | --- | ---: | --- |
| Library | [v14](library-v14.png) | [14.2.49](library-49.png) | 52,280 | Tab order, default sort, action icons and text |
| History | [v14](history-v14.png) | [14.2.49](history-49.png) | 5,508 | Empty state position, text and icon rendering |
| Statistics | [v14](stats-v14.png) | [14.2.49](stats-49.png) | 168,325 | Heading, Wrapped placement, period selector, chart spacing |

The signed-out Kotlin engine also handled switching list and grid, creating a disposable playlist, opening its menu, confirming deletion and opening Appearance settings. Home showed the retry state. Guest DNS refused the music service lookup.

## Offline interaction checks

The Windows release runner received an eight-song test queue and static search data through standard input. The [queue](q.png) opens on the right and [lyrics](lyrics.png) on the left. Ctrl+F opened search from Now Playing. Selecting the featured [search result](search.png) opened [playlist detail](playlist.png). The filter narrowed the list at wide and compact widths. These fixtures do not verify service responses, live artwork, synchronization, audio playback or exact pixel matches. The input tool dropped an initial capital in two fields. The cause is unresolved.

Static analysis passed. All 178 tests passed on both Windows and Linux. Windows used cached dependencies. Signed-in layouts, dark mode, other DPI settings, advanced dialogs and animation frame pacing still need comparison.

## Windows follow-up for 14.2.52+53

The goal is visual parity with v14. The original captures, comparison area and RGB test are unchanged. Run `python3 docs/audit/screens49/compare52.py` for the new captures.

| Panel | Different pixels in 14.2.49 | Different pixels in 14.2.52 | Remaining differences |
| --- | ---: | ---: | --- |
| [Library](library-52.png) | 52,280 | 40,670 | Chip shapes, automatic playlist artwork, import control and New playlist placement |
| [History](history-52.png) | 5,508 | 3,182 | Overflow menu position, icon edges and text |
| [Statistics](stats-52.png) | 168,325 | 71,890 | Palette, text, segment shapes and empty labels |

All counts use 600,160 pixels per screen. The Statistics shuffle button, divider and section arrows now share the reference vertical bounds. The five automatic Library rows also align vertically. The missing Podcasts chip is intentional.

Both Windows and Linux passed 178 tests. The Windows release runner opened the Calendar period from the new menu and showed the current week. Empty History also fit at 420 pixels. These checks cover a signed-out light theme. DNS resolution for the music service remained unavailable.
