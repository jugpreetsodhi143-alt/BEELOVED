# BEELOVED administrator setup

1. Create a normal Supabase Auth account using the email that will be the project owner.
2. In the BEELOVED Supabase SQL Editor, run the following after all three migrations have succeeded. Replace the email with the exact owner account email:

```sql
insert into public.admin_roles (user_id, role)
select id, 'owner'
from auth.users
where lower(email) = lower('YOUR-ADMIN-EMAIL')
on conflict (user_id) do update set role = excluded.role;
```

3. Deploy `apps/admin` as a separate Next.js project. Set:
   - `NEXT_PUBLIC_SUPABASE_URL` to the BEELOVED project URL.
   - `NEXT_PUBLIC_SUPABASE_ANON_KEY` to the BEELOVED public anon key.
   - `SUPABASE_SERVICE_ROLE_KEY` to the BEELOVED service-role key as a server-only environment variable. Never prefix this variable with `NEXT_PUBLIC_`.
4. Restrict the deployment to the intended owner/admins and use HTTPS.
5. Sign in. The app checks the authenticated user's row in `admin_roles`. Ordinary member accounts receive no admin access.

## Role permissions

- `owner`: report review, account suspension/restoration and verification status changes.
- `moderator`: report review and account suspension/restoration.
- `support`: read-only access to the admin console and report queue.

Grant or change roles only from the trusted Supabase SQL Editor. There are deliberately no client-side insert/update policies for `admin_roles`.

## Security notes

The Next.js API verifies the Supabase session and admin role on the server for every moderation request. It uses the service-role key only inside server route handlers. Do not deploy the admin app with the service key exposed to browser code. Audit entries are written for member and report status changes. If an audit write fails, stop moderation and investigate.
