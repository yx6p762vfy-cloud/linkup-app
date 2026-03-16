import Stripe from "https://esm.sh/stripe@13.3.0";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }

  try {
    const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY") ?? "", {
      apiVersion: "2023-10-16",
    });

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    );

    const signature = req.headers.get("stripe-signature") ?? "";
    const webhookSecret = Deno.env.get("STRIPE_WEBHOOK_SECRET") ?? "";
    const body = await req.text();

    const event = stripe.webhooks.constructEvent(body, signature, webhookSecret);

    if (event.type === "checkout.session.completed") {
      const session = event.data.object as Stripe.Checkout.Session;
      const userId = session.metadata?.user_id;
      const sparksAmount = parseInt(session.metadata?.sparks_amount ?? "0");

      if (userId && sparksAmount > 0) {
        const { data: profile } = await supabase
          .from("profiles")
          .select("sparks_balance")
          .eq("id", userId)
          .single();

        const current = profile?.sparks_balance ?? 0;

        await supabase
          .from("profiles")
          .update({ sparks_balance: current + sparksAmount })
          .eq("id", userId);

        await supabase.from("sparks_transactions").insert({
          user_id: userId,
          amount: sparksAmount,
          type: "purchase",
          description: `Achat de ${sparksAmount} Sparks`,
        });
      }
    }

    return new Response(
      JSON.stringify({ received: true }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );

  } catch (e) {
    return new Response(
      `Webhook error: ${e.message}`,
      { status: 400 }
    );
  }
});