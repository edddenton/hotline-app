# Kit fonts

Display titles are drawn as SVG outlines from `engine/hotline-assets/glyphs.json`. Issue builds use those outlines alone. The font files are not copied into a built issue. Small text uses the OFL web fonts in `fonts/hotline/`, which are copied into each issue.

| Font | Role | Author / source | License |
| --- | --- | --- | --- |
| Hiatus | Masthead, headings, block names, section titles | Khurasan. Download from [DaFont](https://www.dafont.com/) or [Creative Fabrica](https://www.creativefabrica.com/), searching for Hiatus by Khurasan. Author site: [khurasanstudio.com](https://www.khurasanstudio.com) | Author readme: free for personal and commercial use. Redistribution of the font file is not clearly allowed, so the `.ttf` and `.otf` are not in this repository. |
| Michroma | Date line, set titles, single-photo names, section kickers | The Michroma Project Authors, [googlefonts/Michroma-font](https://github.com/googlefonts/Michroma-font) | SIL Open Font License 1.1, `fonts/michroma/Michroma-OFL.txt` |
| Inter Tight | Body text | The Inter Tight Project Authors | SIL OFL, `fonts/hotline/OFL.txt` |
| Instrument Serif | Names, commentary, captions | The Instrument Serif Project Authors | SIL OFL, `fonts/hotline/OFL.txt` |
| JetBrains Mono | Labels, numbers, footers | The JetBrains Mono Project Authors | SIL OFL, `fonts/hotline/OFL.txt` |

Hiatus replaces Streamster and Michroma replaces Wheel Turn.

Hiatus covers printable ASCII plus `¢ £ ¥ × ÷`. A character it does not have is replaced with a close ASCII stand-in when one exists, otherwise `?`, and the build prints a warning. Michroma covers Latin-1 and the punctuation used by the kit.

## Regenerate the outlines

Michroma is already in `fonts/michroma/`. Hiatus is needed only to rebuild `glyphs.json`:

1. Download Hiatus by Khurasan from DaFont or Creative Fabrica.
2. Put `Hiatus.ttf` in `kit/fonts-local/`. That folder is gitignored.
3. From `kit/`:

```bash
pip install fonttools
python tools/build_glyphs.py
```

Commit the updated `engine/hotline-assets/glyphs.json`. Do not commit the Hiatus font files.
