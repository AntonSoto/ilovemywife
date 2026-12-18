// tw-notify: la llama un Database Webhook al insertar en tw_posts (o tw_comments)
// y manda una notificación push (FCM) a todos los dispositivos del otro.
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const SITE_URL = Deno.env.get("SITE_URL");

const b64url = (b: Uint8Array) =>
  btoa(String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

async function googleAccessToken(sa: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const enc = (o: unknown) => b64url(new TextEncoder().encode(JSON.stringify(o)));
  const unsigned = `${enc({ alg: "RS256", typ: "JWT" })}.${enc({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  })}`;
  const der = Uint8Array.from(atob(sa.private_key.replace(/-----[^-]+-----|\s/g, "")), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned)));
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=${unsigned}.${b64url(sig)}`,
  });
  if (!r.ok) throw new Error(`Google OAuth: ${await r.text()}`);
  return (await r.json()).access_token;
}

Deno.serve(async (req) => {
  // No nos fiamos del cuerpo: releemos la fila con service role y solo avisamos si es de hace < 2 min.
  const { table: t, record: r } = await req.json();
  const table = t === "tw_comments" ? "tw_comments" : "tw_posts";
  const { data: record } = await db.from(table).select("author_id, body, created_at").eq("id", r?.id).maybeSingle();
  if (!record || Date.now() - Date.parse(record.created_at) > 120_000) {
    return new Response("ignorado", { status: 400 });
  }

  const { data: author } = await db.from("tw_profiles").select("display_name").eq("id", record.author_id).maybeSingle();
  const name = author?.display_name ?? "Alguien";
  const title = table === "tw_comments" ? `${name} ha comentado` : `${name} ha publicado`;
  const body = (record.body || "📷 Foto").slice(0, 140);

  const { data: tokens, error } = await db.from("tw_push_tokens").select("token").neq("user_id", record.author_id);
  if (error) return new Response(error.message, { status: 500 });
  if (!tokens?.length) return new Response("sin destinatarios");

  const sa = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT") ?? "null");
  if (!sa) return new Response("falta FCM_SERVICE_ACCOUNT", { status: 500 });
  const access = await googleAccessToken(sa);
  await Promise.all(tokens.map(async ({ token }) => {
    const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
      method: "POST",
      headers: { authorization: `Bearer ${access}`, "content-type": "application/json" },
      body: JSON.stringify({
        message: {
          token,
          notification: { title, body },
          android: { priority: "high" },
          ...(SITE_URL ? { webpush: { fcm_options: { link: SITE_URL } } } : {}),
        },
      }),
    });
    // 404 = UNREGISTERED: la app se desinstaló o el token caducó.
    if (r.status === 404) await db.from("tw_push_tokens").delete().eq("token", token);
    else if (!r.ok) console.error("FCM", r.status, await r.text());
  }));
  return new Response("ok");
});
