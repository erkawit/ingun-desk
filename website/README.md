# IngUn Desk website

Static site without a build step. Vercel serves this folder from `main`.

- `release.js`: version and download links. While `published` is `false`, the site says that the files are being prepared.
- `index.html`: Thai text. The English is in `app.js`, matched by `data-i`. `site.js` holds what both pages share.
- `manual.html`, `manual.js`: the user guide in Thai and English.
- `api/config.js`: tells the app which meeting server to use.
- `img/`: screenshots of the app with sample files.

`vercel.json` allows the small theme script in each page by its hash, so a changed script needs a new hash.

Font: Anuphan, SIL Open Font License (`fonts/OFL.txt`). The laptop frame is adapted from modern-devices.css (`licenses/modern-devices.txt`).
