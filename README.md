# BuildX — Multi-user project platform

Dark, planet-themed developer workspace for creating, storing, showcasing, and publishing software projects.

This package improves the existing **BuildX Planet Edition** single-file app:

- Preserves the black / lime aesthetic, WebGL asteroid-belt planet, and mobile-first layout
- Generic accounts (not tied to any personal name)
- Local demo mode (IndexedDB) that works offline / on `file://`
- Optional Supabase cloud: auth, profiles, public/private projects, storage
- Honest membership UI (no fake payments)
- Netlify-ready static deploy

---

## Quick start (local demo)

1. Open `index.html` in a modern browser (Chrome / Edge recommended for WebGL2).
2. Click **Enter BuildX** or **Guest mode**.
3. Create projects, upload files/ZIPs, edit profile — data stays on this device until Supabase is configured.

No backend required for demo mode.

---

## Project structure

```
buildx/
├── index.html              # Complete app (UI + logic + planet WebGL + JSZip)
├── netlify.toml            # Static deploy + SPA fallbacks
├── public/
│   └── _redirects          # Netlify client-side routing safety
├── supabase/
│   ├── schema.sql          # Tables, triggers, RLS, plan helpers
│   └── storage-policies.sql # Private bucket access policies
└── README.md               # This file
```

The app remains a **single HTML file** so the original deployment style still works. Supporting files are for production setup only.

---

## Supabase setup (required for real multi-user)

### 1. Create a project

1. Go to [supabase.com](https://supabase.com) → New project.
2. Copy **Project URL** and **anon public** key (Settings → API).

### 2. Run the schema

1. SQL Editor → New query.
2. Paste and run `supabase/schema.sql`.
3. Confirm tables: `profiles`, `projects`, `project_files`, `subscriptions`.

### 3. Storage bucket

1. Storage → New bucket → name: `project-files` → **Private**.
2. Open `supabase/storage-policies.sql` in the SQL Editor and run it after the bucket exists.
3. Path convention used by the app: `{user_id}/{project_id}/{filename}`.

### 4. Auth

1. Authentication → Providers → enable **Email**.
2. (Optional) Disable “Confirm email” while testing, then re-enable for production.
3. Site URL / redirect URLs: your Netlify domain (e.g. `https://your-site.netlify.app`).

### 5. Connect the frontend

In the running app:

1. Open **Settings & account**.
2. Enter Supabase Project URL (`https://xxxx.supabase.co`) and the **anon** key.
3. Save. The UI switches from “Local demo mode” to “Cloud ready”.
4. Sign up / sign in. Projects and profile sync per user.

Config is stored in `localStorage` under `buildx_public_backend_config` (public keys only — never the service role key).

Environment-style alternative for a future build step:

```
SUPABASE_URL=https://xxxx.supabase.co
SUPABASE_ANON_KEY=eyJ...
```

---

## Plans & limits

| Plan  | Price        | Repositories | Storage (app default) |
|-------|--------------|--------------|------------------------|
| Free  | ₹0           | 10           | 1 GB                   |
| Pro   | ₹49 / month  | 20           | 5 GB                   |
| Ultra | ₹199 / month | 100          | 25 GB                  |

- Client-side limits improve the experience; database triggers enforce repository counts and recorded file-metadata quotas in cloud mode. Direct Storage uploads still need monitoring/Edge Function enforcement for a strict total-byte quota.
- Paid benefits are **not** activated by clicking Upgrade.
- `profiles.plan` is the source of truth once cloud is connected.
- Payment requires a real provider + **server-side** verification (see below).

---

## Payment integration (not included in this HTML)

Do **not** put secret keys or “payment successful” fakes in the browser.

Recommended path:

1. **Razorpay** or **Stripe** Checkout / Payment Links for INR.
2. Netlify Function or Supabase Edge Function as webhook receiver.
3. On verified payment:
   - Update `profiles.plan` (`pro` / `ultra`).
   - Upsert `subscriptions` with `provider`, `provider_sub_id`, `current_period_end`.
4. Use the **service_role** key only inside the server function.
5. Client reloads profile and applies the new repo/storage limits.

Until that webhook exists, membership buttons only show an honest notice: checkout is not connected.

---

## Netlify deployment

1. Push this folder (or only `index.html` + `public/_redirects`) to a Git repo.
2. Netlify → New site from Git → publish directory = site root (or the folder that contains `index.html`).
3. `netlify.toml` sets headers and SPA-friendly redirects.
4. After deploy, open the HTTPS URL and configure Supabase Site URL / redirects to match.

**Important:** Real public sharing, auth callbacks, and cross-device sync need HTTPS + Supabase. `file://` and pure local mode cannot host public profile links.

Optional later: add `manifest.webmanifest` + service worker for a full PWA. The current single-file edition intentionally avoids claiming installable-app behavior without those assets.

---

## Demo showcase projects

- **BuildX** and **Dhrona** appear as **sample / demonstration** cards only.
- They are clearly marked as samples and do **not** include original private source archives unless a user uploads their own files.
- Real user projects are separate records (local IndexedDB or Supabase).

---

## Feature checklist

### Completed in this build

- [x] Dark futuristic UI + planet WebGL scene preserved
- [x] Mobile-first responsive layout
- [x] Generic onboarding (Enter / Guest) — not bound to a personal account
- [x] Registration & login via Supabase Auth (when configured)
- [x] Local-only workspace when Supabase is missing
- [x] Profile edit: name, username, bio, skills
- [x] Create / edit / delete projects
- [x] File & ZIP upload, preview, download, ZIP export
- [x] Public vs private visibility (real access control only with Supabase RLS)
- [x] Explore: public projects + samples
- [x] Plan cards: Free / Pro (₹49) / Ultra (₹199)
- [x] Client-side free-plan limits (10 repos, 1 GB)
- [x] No fake payment success
- [x] Supabase schema + RLS SQL
- [x] Netlify-oriented structure and instructions

### Needs your accounts / config

- [ ] Supabase project + running `schema.sql`
- [ ] Private storage bucket `project-files` + run `supabase/storage-policies.sql`
- [ ] Auth email templates / production Site URL
- [ ] Payment provider + webhook that updates `profiles.plan`
- [ ] Optional: Netlify Functions for deploy tokens (never put PATs in HTML)
- [ ] Optional: full PWA manifest + service worker

---

## Security notes

- Only the **anon** key is used in the browser.
- RLS ensures private projects and their file metadata are not readable by other users when both SQL files have been applied. The Storage policies separately protect the private bucket.
- Service role and payment secrets must stay on the server.
- In pure local mode, “private” is a label only — anything on the device is accessible to that browser profile.

---

## Testing notes (this environment)

- Static structure, schema, and messaging were reviewed and updated.
- Full end-to-end cloud tests require a live Supabase project and cannot be completed without your credentials.
- WebGL planet requires WebGL2; a `no-webgl` fallback class is applied if the context fails.
- After you configure Supabase, verify: signup → profile save → create public project → open Explore in another browser/incognito → confirm private project is hidden.

---

## Known limitations

1. Single-file architecture: large HTML (JSZip + shaders + app). Splitting into a Vite/React app is possible later but not required for Netlify.
2. Plan upgrades are UI + schema ready; activation is webhook-dependent.
3. Cloud file-size quota checks run when file metadata is inserted. For strict protection against direct Storage uploads that bypass metadata, move uploads behind a Supabase Edge Function and enforce byte quotas there.
4. Deployments view explains Netlify Drop as the safe path until a server-side deploy integration exists.

---

## Support path

1. Configure Supabase using `supabase/schema.sql`.
2. Deploy `index.html` to Netlify.
3. Connect URL + anon key in Settings.
4. Add payment webhook when you are ready to sell Pro/Ultra.
