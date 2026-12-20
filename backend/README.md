# Lostly API

The backend is a Shelf REST API. Its code is organized by responsibility under
`lib/`:

- `routes/` registers HTTP endpoints and connects them to controllers.
- `controllers/` handles requests, validates input, and builds HTTP responses.
- `services/` contains application workflows such as authentication.
- `repositories/` owns database queries.
- `models/` defines data returned by repositories and services.
- `middleware/` contains shared HTTP middleware.
- `config/` contains database and environment configuration.

Run the API from `backend/` with `dart run bin/server.dart`. Apply database
migrations and seed data with `dart run bin/setup_database.dart`.

## Deploy the API on Vercel

1. Import this repository into a Vercel project and select the branch containing
   the deployment files. Set **Root Directory** to `backend` and **Framework
   Preset** to **Other**. The repository's `vercel.json` supplies the build
   command. Leave the dashboard's Output Directory override off.
2. Add the existing `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`,
   `DB_PASSWORD`, and `JWT_SECRET` values under **Settings → Environment
   Variables**. Keep the JWT secret if existing sessions should stay valid.
   Database connections on Vercel default to verified TLS
   (`DB_SSL_MODE=verifyFull`). Supabase connections use the bundled public
   Supabase CA certificate automatically. For another provider's custom root
   CA certificate, set `DB_SSL_ROOT_CERT` to its PEM contents in Vercel. Keep
   `DB_HOST` set to the provider's certificate-matching hostname; do not use
   `DB_SSL_MODE=require` as a permanent workaround because it skips certificate
   validation. The build does not run migrations or seeds.
3. Copy `SUPABASE_URL`, `SUPABASE_MEDIA_BUCKET`, and `SUPABASE_SECRET_KEY`
   into the same environment for report photos. Set `RESEND_API_KEY` if you
   use email, and set `PUBLIC_URL` to the public backend origin, for example
   `https://lostlybackend.vercel.app`, for password reset links.
4. From `backend/`, with `.env` pointing to the same PostgreSQL database as
   Vercel, run `dart run bin/setup_database.dart --migrations-only` before
   deploying. This applies pending schema changes, including admin moderation,
   without loading sample data.
5. Deploy and open `https://<your-project>.vercel.app` or
   `https://<your-project>.vercel.app/api/health`. Both return
   `{"status":"ok"}`. Check sign-in and open a report with a stored photo
   before switching the app to the new URL.
6. The Flutter app defaults to `https://lostlybackend.vercel.app/api`.
   Assign that domain to the backend project or build the app with
   `--dart-define=LOSTLY_API_URL=https://<your-project>.vercel.app/api`.

The build compiles the Shelf backend to a Linux x64 Dart executable and bundles
it with a small Node.js bridge in one Vercel Function. All `/api/*` requests
reach the existing Shelf router. Local development still uses
`dart run bin/server.dart`. Keep secret values in the Vercel environment or
the local ignored `.env` file.

## Media storage

Lost and found report photos use a private Supabase Storage bucket. Set
`SUPABASE_URL`, `SUPABASE_MEDIA_BUCKET`, and `SUPABASE_SECRET_KEY` in the backend
environment. The bucket must accept PNG uploads. PostgreSQL stores each object
path and the API signs photo URLs when it returns authorized reports.

Run `dart run bin/migrate_item_photos.dart` from `backend/` to copy existing
inline item photos to the configured bucket. The command can be rerun after an
interruption. Existing inline photos remain readable until they are migrated.

With Storage configured, the normal database setup also attaches representative
photos to seeded demo reports. Run `dart run bin/seed_demo_photos.dart` from
`backend/` to apply just the photos. Reports with an existing photo are skipped.

Set `JWT_SECRET` in the backend environment (at least 32 bytes) before starting
the API. Authentication returns an HS256 bearer token that is valid for 30
days. After that the app returns to the welcome screen and the user signs in
again. Profile and user-owned report endpoints require that token.

Authenticated account endpoints:

- `PATCH /api/users/me` updates the name, optional phone number, and city.
- `PATCH /api/users/me/password` changes the password after verifying the
  current password.
- `GET` and `PATCH /api/users/me/settings` read and save notification,
  location, theme, and language preferences.

Communities and events:

- `GET /api/communities/my` and `GET /api/communities/discover` list joined
  communities and public communities available to join.
- `POST /api/communities` accepts `name`, `category`, `visibility`, and an
  optional `event` object. Event fields are `title`, `locationText`,
  `latitude`, `longitude`, `radiusMeters`, `startsAt`, and `endsAt`.
- `GET /api/communities/:id` returns community details, members, open reports,
  matches, and the active event. `POST /api/communities/:id/events` adds an
  event; `GET /api/communities/events/:eventId` returns its zone counts.
- `GET /api/communities/invites/preview/:code` previews a valid invite without
  authentication. `POST /api/communities/join` accepts either `invite_code`
  or a public `community_id`.
- `POST /api/communities/:id/invites/regenerate` revokes existing invites and
  creates a new seven-day invite. Community creation and invite regeneration
  return the invite code and slug.

All community endpoints except invite preview require authentication. Private
community reports and details are visible only to current members.
`GET /api/reports/publication-options` lists the signed-in user's communities.
For publication, send `communityId: null` for the public feed, a community ID
to post as a member, or an additional `communityEventId` to post to an event
in that community. Requests that omit `communityId` retain automatic association
with an active event zone. Community event associations are stored separately
from legacy group events.

The matching schema changes are applied by the ordered SQL migrations in
`database/migrations/`.

Publishing an open report compares it with open reports of the opposite type
and the same category from other active users. Public reports and reports in
public groups are eligible regardless of community. Private group reports and
private report details are excluded from automatic matching.

The score weighs occurrence time (25%), distance between reported areas (30%),
public title and description (30%), and comparable photos (15%). Missing
signals redistribute their weight. Candidates must be within 30 days and have
supporting text or photo evidence. Photo comparison uses a low-resolution
color fingerprint, so similar angles and framing work best. The API keeps up
to 20 qualifying suggestions per publication and stores scores from 0 to 1.

Run `dart run bin/backfill_report_matches.dart` from `backend/` after migrating
to preview how many suggestions would be added for existing open lost reports.
Add `--apply` to save suggestions. Existing match scores, requests, and
conversations are preserved. Use `--apply --fingerprint-photos` to fingerprint
eligible PNG and JPEG photos from inline data or Supabase item paths first.
The backfill skips unreadable, oversized, and nearly uniform images.

In PowerShell, generate a random key for the current terminal before running
the server:

```powershell
$bytes = New-Object byte[] 32
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$rng.GetBytes($bytes)
$env:JWT_SECRET = [Convert]::ToBase64String($bytes)
$rng.Dispose()
dart run bin/server.dart
```

For reuse across terminals, put the generated value in the ignored `backend/.env`
file as `JWT_SECRET=<value>`.

### Administrator access

Lostly has exactly one administrator account. Its credentials live in the
ignored `backend/.env`:

```
ADMIN_NAME=Lostly Admin
ADMIN_EMAIL=admin@example.com
ADMIN_PASSWORD=<strong password>
```

`dart run bin/setup_database.dart` creates it automatically. To create it, or to
apply a changed password, without running the rest of setup, run from
`backend/`:

```powershell
dart run bin/create_admin.dart
```

The command makes that account the only one with the `admin` role and adds a
unique index so the database cannot hold a second administrator. There is no
way to promote other accounts from the app or API.

Sign in with these credentials. Lostly opens
the moderation dashboard automatically. Tap **User view** to use the normal
app, then **Administration** in the profile to return to the dashboard.

Administrators can review flagged posts and safety reports, manage warnings,
and suspend or restore accounts. Regular users can flag posts from the item
details menu and view their own safety reports from their profile.
