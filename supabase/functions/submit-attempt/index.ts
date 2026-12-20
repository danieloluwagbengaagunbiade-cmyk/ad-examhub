import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") {
    return Response.json({ error: "Method not allowed" }, { status: 405, headers: corsHeaders });
  }

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anonKey || !serviceKey) {
    return Response.json({ error: "Server configuration is incomplete" }, { status: 500, headers: corsHeaders });
  }

  const authorization = req.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return Response.json({ error: "Sign-in is required" }, { status: 401, headers: corsHeaders });
  }

  try {
    const token = authorization.slice("Bearer ".length);
    const authClient = createClient(url, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await authClient.auth.getUser(token);
    if (authError || !authData.user) {
      return Response.json({ error: "Your session is invalid or expired" }, { status: 401, headers: corsHeaders });
    }

    const body = await req.json();
    if (typeof body?.attemptId !== "string" || !Array.isArray(body?.answers)) {
      return Response.json({ error: "attemptId and answers are required" }, { status: 400, headers: corsHeaders });
    }
    if (body.answers.length > 500) {
      return Response.json({ error: "Too many answers in one submission" }, { status: 400, headers: corsHeaders });
    }
    const answers = body.answers.map((item: { questionId?: unknown; selectedOption?: unknown }) => {
      if (typeof item?.questionId !== "string" || !["A", "B", "C", "D"].includes(String(item?.selectedOption))) {
        throw new Error("Each answer needs a questionId and an A, B, C or D selection");
      }
      return { question_id: item.questionId, selected_option: item.selectedOption };
    });

    const admin = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data, error } = await admin.rpc("submit_exam_attempt", {
      p_attempt_id: body.attemptId,
      p_student_id: authData.user.id,
      p_answers: answers,
    });
    if (error) {
      return Response.json({ error: error.message }, { status: 400, headers: corsHeaders });
    }
    return Response.json({ result: data?.[0] ?? null }, { headers: corsHeaders });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Unable to submit exam";
    return Response.json({ error: message }, { status: 400, headers: corsHeaders });
  }
});
