import Stripe from "https://esm.sh/stripe@13.3.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }

  try {
    const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY") ?? "", {
      apiVersion: "2023-10-16",
    });

    const { sparks_amount, price_cents, user_id } = await req.json();
    const origin = req.headers.get("origin") ?? "http://localhost:3000";

    const session = await stripe.checkout.sessions.create({
      payment_method_types: ["card"],
      line_items: [{
        price_data: {
          currency: "eur",
          product_data: {
            name: `${sparks_amount} Sparks`,
            description: `Recharge de ${sparks_amount} Sparks pour LinkUp`,
          },
          unit_amount: price_cents,
        },
        quantity: 1,
      }],
      mode: "payment",
      success_url: `${origin}?payment=success&sparks=${sparks_amount}&user=${user_id}`,
      cancel_url: `${origin}?payment=cancelled`,
      metadata: {
        user_id,
        sparks_amount: sparks_amount.toString(),
      },
    });

    return new Response(
      JSON.stringify({ url: session.url, session_id: session.id }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );

  } catch (e) {
    return new Response(
      JSON.stringify({ error: e.message }),
      { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});