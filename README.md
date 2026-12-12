# MisFrame v0.1
1. Create a Supabase project. Open SQL Editor, paste setup.sql and run once in a fresh project.
2. In project settings / Connect, copy project URL and publishable key (legacy anon key also works). Put them in config.js. Never use secret or service_role keys.
3. Create a GitHub repository, upload index.html and config.js to its root. In Settings > Pages deploy from main / root. Open the Pages URL.
4. Host on phone, open theater on tablet using the theater link (copy its browser URL if needed), scan lobby QR on another phone. Pick avatars, ready up, start test. State polls every 1.5 seconds.
Prototype only: no drawing, workshop, or movie yet. Music is an original simple synthesized placeholder; avatars are emoji. Browser requires a tap for audio. No automatic disconnect cleanup, room expiry, rate limiting or abuse protection; room codes are discoverable and nicknames public to anyone with code. Use only for short trusted tests, no personal information. Delete test rooms in Supabase afterward. Not production ready. CDN internet access required.
