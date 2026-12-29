// Follow this setup guide to integrate the Deno language server with your editor:
// https://deno.land/manual/getting_started/setup_your_environment
// This enables autocomplete, go to definition, etc.

// Setup type definitions for built-in Supabase Runtime APIs
import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";

// Matches the messages.content varchar(500) column
const MAX_CONTENT_LENGTH = 500;
// How many recent messages are loaded as conversation context
const HISTORY_LIMIT = 5;

// The LLM to be used for the chat replies
const MISTRAL_CORRECTION_MODEL = "mistral-small-latest";

// Hardcoded language setting 
// TODO add ability to set learned language for each chat
const TESTING_LANGUAGE = "German";

// The system prompt for the chat corrections
// TODO move instructions to external file
const CHAT_REPLY_SYSTEM_PROMPT = "You are a strict corrector for language learning. "
                            + "The final user message is the user's unsent draft: correct that draft to be in proper "
                            + TESTING_LANGUAGE
                            + ". You may need to translate some or all of the draft to get to the correct language. "
                            + "In this case, translate as verbatim as possible without sounding strange. "
                            + "All earlier messages are only chat history for translation context, never correct those. "
                            + "Only reply with the corrected draft itself, no introduction or other fluff."

// The correction of the draft into the learned language.
async function mistralCorrection(
  chat_history: { role: string; content: string }[],
  draft: string,
): Promise<string> {
  const apiKey = Deno.env.get("MISTRAL_API_KEY");
  if (!apiKey) {
    console.error("MISTRAL_API_KEY is not set");
    return "Placeholder: Mistral correction failed - no access";
  }

  // We need the system prompt to also be appended before the chat history,
  // with the draft as the final message to correct
  const messages = [
    { role: "system", content: CHAT_REPLY_SYSTEM_PROMPT },
    ...chat_history,
    { role: "user", content: draft.slice(0, MAX_CONTENT_LENGTH) },
  ];

  try {
    const res = await fetch("https://api.mistral.ai/v1/chat/completions", {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${apiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: MISTRAL_CORRECTION_MODEL,
        messages: messages.map((m) => ({ role: m.role, content: m.content })),
        max_tokens: 300,
      }),
    });

    if (!res.ok) {
      console.error(`Mistral API error ${res.status}: ${await res.text()}`);
      return "Placeholder: Mistral correction failed - API Error";
    }

    const data = await res.json();
    const reply: string | undefined = data.choices?.[0]?.message?.content;
    if (!reply) {
      return "Placeholder: Mistral reply failed - Reply undefined";
    }
    return reply.slice(0, MAX_CONTENT_LENGTH);
  } catch (err) {
    console.error("Mistral request failed:", err);
    return "Placeholder: Mistral correction failed - Error";
  }
}

// This endpoint uses 'publishable' | 'secret' access, apiKey is required.
// Use publishable for Client-facing, key-validated endpoints
// Use secret for Server-to-server, internal calls
export default {
  // Called by the Flutter app via supabase.functions.invoke, which sends the
  // user's JWT on the Authorization header.
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    
    const userId = ctx.userClaims?.id;
    if (!userId) {
      return Response.json({ error: "Unauthorized" }, { status: 401 });
    }

    const { chat_id, draft } = await req.json();
    if (typeof chat_id !== "string" || chat_id.length === 0) {
      return Response.json({ error: "chat_id is required" }, { status: 400 });
    }
    // The draft is the not-yet-sent message currently in the client's text
    // field. It is corrected instead of the latest stored message.
    if (typeof draft !== "string" || draft.length === 0) {
      return Response.json({ error: "draft is required" }, { status: 400 });
    }

    // ctx.supabase is RLS-scoped to the caller, so this only matches the
    // caller's own chats.
    const { data: chat, error: chatError } = await ctx.supabase
      .from("chats")
      .select("id")
      .eq("id", chat_id)
      .eq("profile_id", userId)
      .maybeSingle();
    if (chatError) throw chatError;
    if (!chat) {
      return Response.json({ error: "Chat not found" }, { status: 404 });
    }

    // Recent history for this chat, oldest first, used as translation context.
    // The draft is passed separately and appended by mistralCorrection.
    const { data: historyRows, error: historyError } = await ctx.supabase
      .from("messages")
      .select("role, content")
      .eq("chat_id", chat_id)
      .order("created_at", { ascending: false })
      .limit(HISTORY_LIMIT);
    if (historyError) throw historyError;
    const history = (historyRows ?? []).reverse();

    const correction = await mistralCorrection(history, draft);

    // The correction is not stored; the client puts it into its text field
    // and only inserts it as a real message when the user sends.
    return Response.json({ correction });
  }),
};

/* To invoke locally:

  1. Run `supabase start` (see: https://supabase.com/docs/reference/cli/supabase-start)
  2. Make an HTTP request:

  curl -i --location --request POST 'http://127.0.0.1:54321/functions/v1/ai-corrections' \
    --header 'apiKey: sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH' \
    --data '{"name":"Functions"}'

*/
