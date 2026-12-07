// Deployed to pip-crm (ouckdjvsxozksskinkzf) as Edge Function `delete-account` (verify_jwt: true).
// This copy is for the record; redeploy from here if it changes.
//
// delete-account: a signed-in member deletes their own account (member app, Me → Account).
// 1. public.delete_my_account() runs as the member: anonymises the profile and cancels future
//    bookings, waitlist spots and memberships. History stays.
// 2. With the service role (server-side only): remove the avatar file and the auth user.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const authHeader = req.headers.get("Authorization") ?? "";
  const url = Deno.env.get("SUPABASE_URL")!;
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

  // Acting as the member: who are they?
  const asMember = createClient(url, anonKey, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false },
  });
  const { data: userData, error: userError } = await asMember.auth.getUser();
  if (userError || !userData?.user) return json({ error: "not_signed_in" }, 401);
  const uid = userData.user.id;

  // Database rules first (refuses staff accounts).
  const { error: rpcError } = await asMember.rpc("delete_my_account");
  if (rpcError) {
    const code = /staff_account/.test(rpcError.message) ? "staff_account" : "delete_failed";
    console.error("delete_my_account failed", rpcError.message);
    return json({ error: code }, code === "staff_account" ? 403 : 500);
  }

  const admin = createClient(url, serviceKey, { auth: { persistSession: false } });

  // Profile photo (private bucket, {uid}/avatar.jpg). A missing file is fine.
  const { error: storageError } = await admin.storage.from("avatars").remove([`${uid.toLowerCase()}/avatar.jpg`]);
  if (storageError) console.error("avatar remove failed", storageError.message);

  const { error: deleteError } = await admin.auth.admin.deleteUser(uid);
  if (deleteError) {
    console.error("auth delete failed", deleteError.message);
    return json({ error: "delete_failed" }, 500);
  }

  return json({ ok: true });
});
