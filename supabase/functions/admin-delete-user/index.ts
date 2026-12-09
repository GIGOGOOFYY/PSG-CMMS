// PSG-CMMS — admin-delete-user Supabase Edge Function
//
// Lets an in-app admin (super_admin / management) remove a user's login
// from Admin · Users. This has to be server-side for the same reason as
// admin-create-user: deleting an auth user requires the service_role key,
// which must never reach the browser.
//
// Deleting the auth user cascades (on delete cascade) to its `profiles`
// row automatically; every other table that references profiles.id uses
// `on delete set null`, so past work orders, labor entries, etc. are kept
// with that field simply cleared rather than being deleted themselves.
//
// Deploy with the Supabase CLI (see README.md "Deploying this function"):
//   supabase functions deploy admin-delete-user --project-ref hrtkrkhcizkqivnldzfj
// Or paste this file into Edge Functions -> admin-delete-user -> Code in
// the Supabase Dashboard and click Deploy (no CLI needed).

import { createClient } from "jsr:@supabase/supabase-js@2";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...CORS },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
  const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;

  try {
    const authHeader = req.headers.get("Authorization") || "";

    // 1. Who is calling?
    const callerClient = createClient(SUPABASE_URL, ANON_KEY, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: { user }, error: userErr } = await callerClient.auth.getUser();
    if (userErr || !user) return json({ error: "Not authenticated." }, 401);

    // 2. Service-role client for the privileged checks/work below.
    const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

    const { data: callerProfile, error: profErr } = await admin
      .from("profiles").select("role").eq("id", user.id).single();
    if (profErr || !callerProfile || !["super_admin", "management"].includes(callerProfile.role)) {
      return json({ error: "You don't have permission to delete users." }, 403);
    }

    // 3. Validate input.
    const body = await req.json().catch(() => ({}));
    const targetId = body.user_id;
    if (!targetId) return json({ error: "Missing user_id." }, 400);
    if (targetId === user.id) return json({ error: "You can't delete your own account." }, 400);

    // 4. Don't allow removing the last super_admin.
    const { count: superAdminCount, error: countErr } = await admin
      .from("profiles").select("id", { count: "exact", head: true }).eq("role", "super_admin");
    if (countErr) return json({ error: countErr.message }, 400);
    const { data: targetProfile } = await admin
      .from("profiles").select("role,full_name").eq("id", targetId).single();
    if (targetProfile?.role === "super_admin" && (superAdminCount || 0) <= 1) {
      return json({ error: "Can't delete the last super admin." }, 400);
    }

    // 5. Delete the auth user — cascades to the profiles row.
    const { error: delErr } = await admin.auth.admin.deleteUser(targetId);
    if (delErr) return json({ error: delErr.message }, 400);

    return json({ ok: true });
  } catch (e) {
    return json({ error: String(e instanceof Error ? e.message : e) }, 500);
  }
});
