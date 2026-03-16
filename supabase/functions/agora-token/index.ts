import { createHmac } from "https://deno.land/std@0.177.0/node/crypto.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// Génère un token RTC Agora
function generateToken(appId: string, appCertificate: string, channelName: string, uid: number, role: number, expireTime: number): string {
  const currentTime = Math.floor(Date.now() / 1000);
  const privilegeExpiredTs = currentTime + expireTime;

  const message = new Uint8Array([
    ...new TextEncoder().encode(appId),
    ...new TextEncoder().encode(channelName),
    ...intToBytes(uid),
    ...intToBytes(role),
    ...intToBytes(privilegeExpiredTs),
  ]);

  const hmac = createHmac("sha256", appCertificate);
  hmac.update(message);
  const signature = hmac.digest("hex");

  return btoa(`${appId}${channelName}${uid}${signature}`);
}

function intToBytes(value: number): Uint8Array {
  const arr = new Uint8Array(4);
  arr[0] = (value >> 24) & 0xff;
  arr[1] = (value >> 16) & 0xff;
  arr[2] = (value >> 8) & 0xff;
  arr[3] = value & 0xff;
  return arr;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }

  try {
    const { channel_name, uid } = await req.json();
    const appId = Deno.env.get("AGORA_APP_ID") ?? "";
    const appCertificate = Deno.env.get("AGORA_APP_CERTIFICATE") ?? "";

    // Si pas de certificate, retourner juste le channel (mode test sans auth)
    if (!appCertificate) {
      return new Response(
        JSON.stringify({ token: null, channel: channel_name, app_id: appId }),
        { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const token = generateToken(appId, appCertificate, channel_name, uid, 1, 3600);

    return new Response(
      JSON.stringify({ token, channel: channel_name, app_id: appId }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (e) {
    return new Response(
      JSON.stringify({ error: e.message }),
      { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
