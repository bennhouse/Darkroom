# Changelog

## Unreleased

- Market completion without lag: the catalogue is normalized once (a ranking now takes ~3 ms instead of ~33) and the suggestions are worked out once per keystroke instead of several times per redraw. White caret in the search box.
- Dark icon, as a professional tool: amber body, light aperture.
- Home: "Aggiungi" is a small text button next to the "Corredo" title instead of a large tile among the lenses; lens photos zoom in a little, smoothly, under the pointer.
- The archive starts empty: no example entries.
- Checklists: the box no longer drops when a step is checked.
- Search boxes (top bar, Market) stop editing on a click elsewhere or Esc, with no caret left blinking.
- The settings button in the top bar opens the settings again.
- Market: JuzaPhoto market ads and MPB / RCE offers sit in the one "Annunci" grid; a "Negozi" filter by the search box shows or hides shops and professional sellers. With a product chosen, shop offers for other models are left out of the clean listings.
- Home: the three bottom columns (In evidenza, Lista desideri, Modificati di recente) line up with the 56 pt page margin like the sections above.
- Titles in the interface's own font and in sentence case: no more small grey spaced capitals. Page blocks have a 14 pt title; side lists keep a small grey group name, as in Finder.
- First-launch content is an example kit (Nikon Z6 III, Z 24-120mm f/4 S, Z 50mm f/1.8 S) with an archive written for it.
- Product photos cut out again from scratch: a key on the white background keeps chrome and glass intact, with no light outline around cameras and lenses, and chrome or silver edges no longer bitten into or jagged; Vision stays as a fallback.
- The shadow under cameras and lenses fades out softly, with no visible edge.
- Market: a wider search bar with inline completion (Tab or →) and ↑↓ to choose.
- A generic search (such as "tamron") opens a list of products to choose from instead of opening one at random.
- Filter by body mount (JuzaPhoto data: Sony E, Nikon Z, Canon RF, Fujifilm X); a lens's page shows its mounts.
- More precise searches on second-hand markets: lens notation made uniform (mm, f/), MPB and RCE shops filtered by brand, listings of other brands' lenses "for Sony" left out.
- Simpler labels ("Price", "Shops", "Reviews", "Kit"…); the Wishes box is gone (now a star); no copy button in the rows of recipes and procedures.
- Links open in the browser without holding up the window.
- Fixed: a damaged library.json is no longer overwritten with the sample data; it is set aside (library.unreadable-<date>.json) and the library is restored from the previous save.
- Fixed: changes made just before quitting are saved (a synchronous save on quit, saves queued one after another).
- Market: the product list loads photos only for the visible rows; the image cache is capped in memory; cached thumbnails are no longer decoded at full resolution.
- Release build with no warnings.
- Copyright in Info.plist.
