# Home and navigation on Windows

Compared the original Windows v14 desktop client with Flutter 14.2.45 and 14.2.47 on Fri, 18 Dec 2026. The silent Windows 11 guest used signed-out profiles with no track playing. This checks the default light theme. Artwork-derived themes and dark mode keep their existing palettes.

[Original](v14.png) · [Before](before.png) · [Updated](after.png)

The captures use a 1,078 pixel client width at 100% scaling. Align the images at the left edge of the client and 54 pixels above the rounded Home panel. The original integrates the system caption buttons into its toolbar. Flutter retains the Windows title bar. Use a lossless 1,078 by 380 crop. From the project root with Pillow installed, run

```sh
python3 scripts/compare-home.py docs/audit/home46/{v14,before,after}.png
```

The script reports every pixel with any RGB difference and writes a difference image beside each candidate. The five fixed regions exclude changing cover images. The service also varies filter labels and order, so the filter comparison includes content differences.

## Windows checks

The Flutter suite passed 178 tests on Windows and Linux. Static analysis passed. The staged Windows app showed bottom navigation at 520 pixels and the rail at 800 and 1,078 pixels. Paging right brought later Speed dial columns into view. Paging left returned to the dice. The 1,078 pixel layout uses 170 pixel tiles and 6 pixel gaps.

The installed version was 14.2.47+48. SHA-256 matched the staged runner, app.so and two engine JARs. The installed and staged comparisons returned identical counts.

| Region | Different pixels before | Different pixels after | Pixels checked |
|---|---:|---:|---:|
| Search | 28,500 | 2,659 | 28,500 |
| Rail | 30,805 | 1,631 | 30,805 |
| Filters | 48,139 | 12,244 | 48,140 |
| Heading | 56,440 | 1,071 | 56,440 |
| Dice | 15,667 | 74 | 28,900 |

All five regions still fail exact equality. The [difference image](after.diff.png) shows text, icon and contour differences. The baseline filter row starts with Energize while the final capture starts with Feel good. The client keeps the service's order. The palette correction removed the one-channel differences across large backgrounds. The dice tile still differs around curved edges. This comparison does not cover other pages, the full toolbar or the original Together destination, which is out of scope.
