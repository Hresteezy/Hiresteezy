// Supabase Edge Function: create-staff
// Lets ONLY the Super Admin create / manage office staff logins.
// The service-role key stays on Supabase's server (auto-provided as an env var) and never reaches the browser.
//
// Deploy: Supabase Dashboard -> Edge Functions -> Deploy a new function -> name: create-staff -> paste this file -> Deploy.
// Keep "Verify JWT" ON.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const ROLES = ["office_admin", "recruitment_manager", "hr_executive", "content_manager"]; // super_admin can never be created here
const PERMS = ["view_applications","update_applications","download_resumes","manage_candidates","view_employers","update_employers",
               "view_contacts","update_contacts","manage_content","manage_settings","manage_jobs","view_analytics","view_logs"];
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json(405, { error: "Method not allowed" });
  try {
    const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

    const token = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
    const { data: u, error: ue } = await admin.auth.getUser(token);
    if (ue || !u?.user) return json(401, { error: "Please sign in again." });

    const { data: me } = await admin.from("staff").select("role, active, email").eq("user_id", u.user.id).maybeSingle();
    if (!me || !me.active || me.role !== "super_admin") return json(403, { error: "Only the Super Admin can manage staff accounts." });

    const b = await req.json();
    const log = (action: string, entity_id: string, details: unknown) =>
      admin.from("activity_logs").insert({ actor_id: u.user.id, actor_email: me.email, action, entity: "staff", entity_id, details });

    if (b.action === "create") {
      const email = String(b.email || "").trim().toLowerCase();
      const password = String(b.password || "");
      const full_name = String(b.full_name || "").trim().slice(0, 120);
      const role = String(b.role || "");
      const permissions = Array.isArray(b.permissions) ? b.permissions.filter((p: string) => PERMS.includes(p)) : [];
      if (!EMAIL.test(email)) return json(400, { error: "Enter a valid email address." });
      if (password.length < 10) return json(400, { error: "Password must be at least 10 characters." });
      if (!full_name) return json(400, { error: "Enter the employee's name." });
      if (!ROLES.includes(role)) return json(400, { error: "Choose a valid role." });

      const { data: cu, error: ce } = await admin.auth.admin.createUser({ email, password, email_confirm: true });
      if (ce || !cu?.user) return json(400, { error: ce?.message || "Could not create the login." });
      const { error: se } = await admin.from("staff").insert({
        user_id: cu.user.id, email, full_name, role, permissions, active: true, created_by: u.user.id,
      });
      if (se) { await admin.auth.admin.deleteUser(cu.user.id); return json(400, { error: se.message }); }
      await log("create_staff", cu.user.id, { email, role });
      return json(200, { ok: true, user_id: cu.user.id });
    }

    if (b.action === "set_password") {
      const password = String(b.password || "");
      if (password.length < 10) return json(400, { error: "Password must be at least 10 characters." });
      const { data: t } = await admin.from("staff").select("role").eq("user_id", b.user_id).maybeSingle();
      if (!t) return json(404, { error: "Staff member not found." });
      const { error } = await admin.auth.admin.updateUserById(b.user_id, { password });
      if (error) return json(400, { error: error.message });
      await log("reset_password", b.user_id, null);
      return json(200, { ok: true });
    }

    if (b.action === "delete") {
      if (b.user_id === u.user.id) return json(400, { error: "You cannot delete your own account." });
      const { data: t } = await admin.from("staff").select("role, email").eq("user_id", b.user_id).maybeSingle();
      if (!t) return json(404, { error: "Staff member not found." });
      if (t.role === "super_admin") return json(400, { error: "The Super Admin cannot be deleted." });
      const { error } = await admin.auth.admin.deleteUser(b.user_id);
      if (error) return json(400, { error: error.message });
      await log("delete_staff", b.user_id, { email: t.email });
      return json(200, { ok: true });
    }

    return json(400, { error: "Unknown action." });
  } catch (e) {
    return json(500, { error: "Server error." });
  }
});
