// La Grimpette : envoie une notification à tout le monde quand une nouvelle voie est publiée.
// Appelée par la base (trigger notify_new_route) avec { "id": "<id de la voie>" }.
// Secret à définir dans Supabase > Edge Functions > Secrets : VAPID_PRIVATE_KEY
import * as webpush from "jsr:@negrel/webpush@0.5.0";
import { createClient } from "npm:@supabase/supabase-js@2";

// Clé publique VAPID (la même que vapidPublicKey dans config.js), en coordonnées x / y.
const X = "VDLLgLK3LTCOA_RvOEugWtfT9SFmExGp5Fh2bNOB-Ic";
const Y = "c-kI35N6gp0Qy2jhXRam9Bt_7wIxCUOBbgAHSInF6-8";
const SITE = "https://la-grimpette.github.io/blocs/";

let server: webpush.ApplicationServer | null = null;
async function appServer() {
  if (server) return server;
  const d = Deno.env.get("VAPID_PRIVATE_KEY");
  if (!d) throw new Error("secret VAPID_PRIVATE_KEY manquant");
  const base = { kty: "EC", crv: "P-256", x: X, y: Y, ext: true };
  const vapidKeys = await webpush.importVapidKeys({
    publicKey: { ...base, key_ops: ["verify"] },
    privateKey: { ...base, d, key_ops: ["sign"] },
  });
  server = await webpush.ApplicationServer.new({ contactInformation: SITE, vapidKeys });
  return server;
}

Deno.serve(async (req) => {
  try {
    const { id } = await req.json().catch(() => ({}));
    if (!id) return new Response("id manquant", { status: 400 });

    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

    // Une voie ne déclenche qu'une seule notification, et seulement juste après sa création.
    const since = new Date(Date.now() - 10 * 60 * 1000).toISOString();
    const { data: route, error } = await db.from("routes")
      .update({ notified: true })
      .eq("id", id).eq("notified", false).gt("created_at", since)
      .select("id, name, wall_id, owner_key").maybeSingle();
    if (error) throw error;
    if (!route) return new Response("rien à envoyer");

    const [{ data: wall }, { data: owner }, { data: subs }] = await Promise.all([
      db.from("walls").select("name").eq("id", route.wall_id).maybeSingle(),
      db.from("users").select("bucque").eq("bucque_key", route.owner_key).maybeSingle(),
      db.from("push_subs").select("endpoint, sub").neq("bucque_key", route.owner_key),
    ]);

    const message = JSON.stringify({
      title: "Nouvelle voie" + (wall?.name ? " sur le " + wall.name : ""),
      body: `« ${route.name} » ouverte par ${owner?.bucque ?? "quelqu'un"}`,
      url: "#voie-" + route.id,
      tag: "voie-" + route.id,
    });

    const app = await appServer();
    let sent = 0;
    await Promise.all((subs ?? []).map(async (s) => {
      try {
        await app.subscribe(s.sub).pushTextMessage(message, { ttl: 24 * 3600 });
        sent++;
      } catch (e) {
        // abonnement expiré (téléphone changé, notifications coupées) : on le retire
        if (e instanceof webpush.PushMessageError && e.isGone()) {
          await db.from("push_subs").delete().eq("endpoint", s.endpoint);
        } else console.error("envoi raté", s.endpoint, e);
      }
    }));
    return new Response(`envoyé à ${sent} téléphone(s)`);
  } catch (e) {
    console.error(e);
    return new Response(String(e), { status: 500 });
  }
});
