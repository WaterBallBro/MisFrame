MisFrame v0.3.2 - Creature update
1. Run upgrade-v032.sql in your existing Supabase project, after v0.3.1.
2. Upload all seven website files (index.html, style.css, engine.js, app.js, workshop.js, assets.js, creatures.js) into your existing GitHub repository. Keep config.js unchanged.
3. Refresh, create a fresh room, try the last creature and random button, then test drawing and premiere. All devices should use v0.3.2.
All 15 original transparent PNGs are embedded unchanged in creatures.js, in rainbow order. The displayed names are temporary. Previous avatar numbers now point to the new artwork. Selection pop and ready wiggle honor reduced motion.
Character drawing and onion-skin canvases are 512x512. Built-in scenes and newly created character placeholders are square; changing character size in Workshop keeps it square. Existing saved keyframe positions and bounds remain intact until resized; images fit within the bounds without stretching. Backgrounds, prop artwork and 16:9 stage are unchanged. Existing server submission size limits still apply. Credits show the lobby cast at the end of the movie.
Keep a v0.3.1 backup. The migration is incremental and does not delete rooms. Live Supabase and actual cross-device testing are not verified here.
