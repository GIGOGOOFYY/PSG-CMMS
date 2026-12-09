// PSG-CMMS — admin-create-user Supabase Edge Function
//
// Lets an in-app admin (super_admin / management) create a new login
// directly from Admin · Users, instead of going into the Supabase
// Dashboard -> Authentication -> Users -> Add user by hand.
//
// This has to be a server-side function: creating an auth user requires
// the service_role key, which must never be shipped to the browser (it
// bypasses RLS on every table). The function uses the caller's own JWT
// only to check *who* is asking, then does the privileged work itself
// with the service_role key, which lives only in this function's
// environment, never in public/index.html.
//
// Deploy with the Supabase CLI (see README.md "Deploying this function"):
//   supabase functions deploy admin-create-user --project-ref hrtkrkhcizkqivnldzfj
//
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are injected automatically by
// the Supabase Edge Functions runtime — no secrets to set by hand.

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

    // 1. Who is calling? (bound to the caller's own JWT — no privileges yet)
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
      return json({ error: "You don't have permission to create users." }, 403);
    }

    // 3. Validate input.
    const body = await req.json().catch(() => ({}));
    const email = (body.email || "").trim().toLowerCase();
    const password = body.password || "";
    const full_name = (body.full_name || "").trim();
    const username = (body.username || "").trim().toLowerCase().replace(/[^a-z0-9]+/g, "");
    const role = body.role || "machine_operator";
    const department = (body.department || "").trim() || null;
    const ROLES = [
      "super_admin","management","maintenance_manager","maintenance_supervisor",
      "mechanical_technician","electrical_technician","utility_technician",
      "storekeeper","production_manager","machine_operator",
    ];
    if (!email || !password || !full_name || !username) {
      return json({ error: "Full name, username and a temporary password are required." }, 400);
    }
    if (password.length < 6) {
      return json({ error: "Password must be at least 6 characters." }, 400);
    }
    if (!ROLES.includes(role)) {
      return json({ error: "Unknown role." }, 400);
    }

    // 3b. Username must be unique (case-insensitive) — check before creating
    //     the auth user so we don't leave a stray auth account behind.
    const { data: existingUsername } = await admin
      .from("profiles").select("id").ilike("username", username).maybeSingle();
    if (existingUsername) return json({ error: "That username is already taken." }, 400);

    // 4. Create the auth user (this also fires the 0004/0016 trigger, which
    //    inserts a default profiles row — we overwrite it below with the
    //    chosen role/department/username so the two never disagree).
    const { data: created, error: createErr } = await admin.auth.admin.createUser({
      email, password, email_confirm: true,
      user_metadata: { full_name },
    });
    if (createErr) return json({ error: createErr.message }, 400);

    const newId = created.user!.id;
    const { error: upsertErr } = await admin.from("profiles").upsert({
      id: newId, full_name, email, role, department, is_active: true, username,
    });
    if (upsertErr) return json({ error: upsertErr.message }, 400);

    return json({ ok: true, id: newId });
  } catch (e) {
    return json({ error: String(e instanceof Error ? e.message : e) }, 500);
  }
});
