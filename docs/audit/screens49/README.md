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

## Windows default light theme in 14.2.53+54

The goal is to match v14 across desktop screens. The five automatic playlist covers match the WebP files at Metrolist+ revision `097d9b19962b348c916cba3de6d4ff961cb659dc` byte for byte. Their original names are `library_cover_*.webp` in the shared Compose drawable directory. Flutter calls the downloaded cover `downloads.webp`.

| Panel | Different pixels in 14.2.52 | Different pixels in 14.2.53 |
| --- | ---: | ---: |
| [Library](library-53.png) | 40,670 | 30,936 |
| [History](history-53.png) | 3,182 | 2,952 |
| [Statistics](stats-53.png) | 71,890 | 16,053 |

Use the same reference and 600,160 pixel area as above. From this directory run

```sh
sed 's/{screen}-52/{screen}-53/' compare52.py | python3 -
```

The largest change comes from the disabled Statistics shuffle button. Its background now uses the v14 surface text color at 10% opacity. Pixel counts are sensitive to flat fills and do not measure interaction quality. Text rasterization, button edges, menu placement and the excluded Podcasts chip still contribute differences.

The Windows release showed [grid artwork](grid-53.png) and [Settings](settings-53.png) with the signed-out engine. The guest container had only loopback connectivity. The offline fixture exercised [search](search-53.png), [playlist detail](playlist-53.png), [expanded queue](player-53.png), docked lyrics and compact playback. Live service, authenticated profiles, dark themes and physical display timing remain unverified in this run. The full Flutter suite passed on Linux and Windows with 178 tests each.
