# Private kit fonts

Streamster and Wheel Turn are personal-use fonts. They are not in this repository.

To regenerate `engine/hotline-assets/glyphs.json`, place:

- `Streamster.ttf`
- `WheelTurn.otf`

in this folder, then run `python tools/build_glyphs.py` from `kit/`.

Issue builds do not need these files. Display text is drawn from the committed glyph outlines.
