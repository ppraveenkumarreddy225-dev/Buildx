# BuildX — completed features & open configuration

## Completed features

1. **Design identity**
   - Dark UI, lime accents, planet / asteroid WebGL scene
   - Responsive mobile-first layout
   - Intro screen with Enter BuildX / Guest mode

2. **Multi-user readiness**
   - Generic empty profile defaults (not bound to a personal name)
   - Sign up, sign in, sign out via Supabase Auth (when configured)
   - Local demo workspace via IndexedDB for guests and offline use
   - Per-user cloud projects and profiles under RLS

3. **Projects**
   - Create, edit, delete
   - Name, description, language/category, tags, README
   - Public / private visibility
   - Multi-file and ZIP upload (size guards)
   - Preview, per-file download, full project ZIP export
   - Free-plan limits enforced in the client (10 repos / 1 GB)

4. **Explore**
   - Sample showcase cards: **BuildX** and **Dhrona** (explicitly marked as demos)
   - Public cloud projects when Supabase is connected
   - Project detail modal with files

5. **Profile**
   - Display name, username, bio, skills
   - Shareable profile link (`?u=username`) when hosted
   - Cloud upsert into `profiles`

6. **Membership**
   - Free / Pro (₹49) / Ultra (₹199) cards
   - Honest messaging: paid checkout is not connected; no fake activation
   - Plan-aware limit helpers in the client (`planLimits()`)

7. **Settings**
   - Supabase URL + anon key configuration (stored only as public values)
   - Clear local vs cloud status

8. **Deploy guidance**
   - Safe Netlify Drop workflow documented in-app
   - No personal access tokens in the frontend

9. **Packaging**
   - `supabase/schema.sql` — tables, trigger, RLS, plan helpers
   - `supabase/storage-policies.sql` — private bucket access policies
   - `netlify.toml` + `public/_redirects`
   - This feature list and README

## Still needs your configuration / accounts

| Item | Why |
|------|-----|
| Supabase project + run `schema.sql` | Real auth, multi-user data, RLS |
| Storage bucket `project-files` + policies | Cloud file upload/download |
| Auth Site URL / redirects for your domain | Login callbacks on Netlify |
| Payment provider + webhook | Activate Pro/Ultra after real payment |
| Optional Netlify Function for deploys | Automated hosting without Drop |
| Optional PWA manifest + SW | Installable app claims |

## Testing status

| Area | Status |
|------|--------|
| Static structure & docs | Delivered |
| Generic profile / samples / plan UI | Patched in `index.html` |
| Client limit helpers | Present |
| Live Supabase E2E | Requires your project credentials (not available in this environment) |
| Live payment | Intentionally not simulated |

## Known limitations

- Private visibility is **enforced only** when Supabase RLS is active; local mode is device-local.
- Service role and payment secrets must never be placed in `index.html`.
- WebGL planet needs WebGL2; falls back gracefully with `no-webgl`.
- Large single HTML (bundled JSZip + shaders) is intentional for the standalone edition.
