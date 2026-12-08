# Artwork

| File | Use |
|---|---|
| `logo.svg` | The mark: a command palette with a highlighted folder row, a file row, and a `+`/`−` changes row. Used at the top of the project README. |
| `logo.png` | 512 × 512 export of `logo.svg`, transparent background. |
| `social-preview.svg` | 1280 × 640 card for the GitHub social preview: the mark, the name and a one-line summary. |
| `social-preview.png` | Export of `social-preview.svg` to upload in the repository's settings (General → Social preview). |

Both SVGs are hand-written and edited as text. The mark is drawn from shapes only, so it needs no fonts. The social preview's text uses Helvetica Neue, falling back to Helvetica or Arial.

## Regenerating the PNGs

On macOS, `sips` converts SVG to PNG with no extra tools. From this folder:

```sh
sips -s format png logo.svg --out logo.png
sips -s format png social-preview.svg --out social-preview.png
```

`sips` draws text in the regular weight only, which is why the social preview uses no bold.

## Colours

| Colour | Hex |
|---|---|
| Panel | `#22303a`, border `#4d6878` |
| Search field | `#34464f` |
| Highlight (amber) | `#e3a35b` |
| Rows | `#a9bcc8` |
| Added | `#4fbf7f` |
| Removed | `#e8675c` |
| Card background | `#141c21` |
