import Stripe from "https://esm.sh/stripe@13.3.0";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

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

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    );

    const { user_id } = await req.json();

    // Récupérer le profil
    const { data: profile } = await supabase
      .from("profiles")
      .select("stripe_account_id, sparks_balance")
      .eq("id", user_id)
      .single();

    if (!profile?.stripe_account_id) {
      throw new Error("Compte Stripe Connect non configuré");
    }

    const sparks = profile.sparks_balance ?? 0;
    if (sparks < 1000) {
      throw new Error("Solde insuffisant (minimum 1000 Sparks)");
    }

    // 70% pour le créateur, 30% pour LinkUp
    const amountCents = Math.floor((sparks / 100) * 0.7 * 100);

    // Transfert vers le compte Connect
    await stripe.transfers.create({
      amount: amountCents,
      currency: "eur",
      destination: profile.stripe_account_id,
      metadata: { user_id, sparks_withdrawn: sparks.toString() },
    });

    // Déduire les sparks et enregistrer la transaction
    await supabase
      .from("profiles")
      .update({ sparks_balance: 0 })
      .eq("id", user_id);

    await supabase.from("sparks_transactions").insert({
      user_id,
      amount: -sparks,
      type: "withdrawal",
      description: `Retrait de ${sparks} Sparks ? ${(amountCents / 100).toFixed(2)} €`,
    });

    return new Response(
      JSON.stringify({ success: true, amount_cents: amountCents }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );

  } catch (e) {
    return new Response(
      JSON.stringify({ error: e.message }),
      { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
