# Hiresteezy – Live korar guide (Banglish)

## GitHub e ki ki upload korbe (repo root e)
`index.html`, `CNAME`, `favicon.ico`, `favicon-48x48.png`, `favicon-96x96.png`, `icon-192.png`, `apple-touch-icon.png`, `admin` folder (folder hishebe drag koro), `supabase` folder, `source` folder.
Purono `hero-idle.mp4` repo te thakle delete koro. Commit koro, 1-2 min por live.

## 1. Database (Supabase)
1. SQL Editor > New query. `supabase/01-schema.sql` er pura content paste kore Run koro. (Abar run korleo safe.)
2. Authentication > Users > Add user > Create new user. Admin email + strong password dao, "Auto Confirm User" ON.
3. `supabase/02-create-super-admin.sql` e `PUT-YOUR-ADMIN-EMAIL-HERE` er jaygay oi email boshao, SQL Editor e Run koro.
4. Authentication > Providers > Email > "Allow new users to sign up" OFF koro.

## 2. Edge Function
Edge Functions > Deploy a new function > naam `create-staff` > `supabase/functions/create-staff/index.ts` er code paste kore Deploy. "Verify JWT" ON rakho.

## 3. Live check
- Tab e logo (favicon) dekho (Ctrl+F5 / hard refresh).
- About e team, Find a Job / Hire Talent / Contact form test.
- `/admin/login/` e login > submissions, resume download, Job postings, Analytics, Team.

## Google search e logo
Favicon file thik jaygay ache, kintu Google nijer somoy nei (kichu din theke 2-3 shoptaho). Tara tomar site abar crawl korar por search result e logo dekhabe. Search Console e URL "Request indexing" dile druto hoy.

## Admin link
Admin: `https://www.hiresteezy.in/admin/login/`. Public site e er kono link nei.
