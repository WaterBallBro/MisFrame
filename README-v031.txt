MisFrame v0.3.1 - Workshop update
Install after v0.3:
1. Run upgrade-v031.sql in the same Supabase SQL Editor (increases scene size limit; retains data).
2. Upload index.html, style.css, engine.js, app.js, workshop.js, assets.js to the existing GitHub repository. Keep config.js unchanged.
3. Refresh and make a new room. Keep a v0.3 backup.

Scene Workshop: landscape screens 800px and up use left properties, center stage/timeline, right cast/artwork. Portrait uses stacked panels. Add Artwork opens a transparent canvas with pen, eraser, fill, undo and color. Import PNG/JPEG/WebP/GIF creates a fixed artwork layer. Select it to move, resize numerically, rotate, adjust opacity, or place in front of cast. Artwork is retained in all remixes. GIF animation uses ImageDecoder when available and within decode limits; otherwise still-frame fallback. Artwork does not yet have its own keyframes. Per-art file limit around 750KB, total encoded art limit 1.7MB. Scenes are saved locally; export backups.
Select a character and Add sound for this character to create a linked independent voice role. Assign a name, context and playback second. The voice remains independently assignable and remixable. The premiere shows the linked character's name briefly when the sound begins; no lip sync or positional sound.
QR invite links auto-join using saved nickname. New visitors enter a nickname and tap Join (room code is filled automatically). Browser audio may require a tap.
JavaScript syntax and HTML structure checked; browser testing was blocked by environment and live Supabase was not tested. Test with trusted friends before public release.
