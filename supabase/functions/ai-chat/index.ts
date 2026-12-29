// Follow this setup guide to integrate the Deno language server with your editor:
// https://deno.land/manual/getting_started/setup_your_environment
// This enables autocomplete, go to definition, etc.

// Setup type definitions for built-in Supabase Runtime APIs
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";

// Matches the messages.content varchar(500) column
const MAX_CONTENT_LENGTH = 500;
// How many recent messages are loaded as conversation context
export const HISTORY_LIMIT = 20;

// The LLM to be used for the chat replies
const MISTRAL_REPLY_MODEL = "mistral-small-latest";

// The system prompt for the chat replies
// TODO improve, add proper language conformity and skill-matching
// TODO move instructions to external file
const CHAT_REPLY_SYSTEM_PROMPT = "You are a friendly chatbot for language learning. "
                            + "The user will spealk to you fully in the language they're trying to learn. "
                            + "Match the users skill level in the spoken languagee - "
                            + "if they're peaking very simple, keep your own language simple."

// The in-language reply from the Mistral chatbot.
export async function mistralReply(
  chat_history: { role: string; content: string }[],
): Promise<string> {
  const apiKey = Deno.env.get("MISTRAL_API_KEY");
  if (!apiKey) {
    console.error("MISTRAL_API_KEY is not set");
    return "Placeholder: Mistral reply failed - no access";
  }

  // We need the system prompt to also be appended before the chat history
  const messages = [
    { role: "system", content: CHAT_REPLY_SYSTEM_PROMPT },
    ...chat_history,
  ];

  try {
    const res = await fetch("https://api.mistral.ai/v1/chat/completions", {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${apiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: MISTRAL_REPLY_MODEL,
        messages: messages.map((m) => ({ role: m.role, content: m.content })),
        max_tokens: 300,
      }),
    });

    if (!res.ok) {
      console.error(`Mistral API error ${res.status}: ${await res.text()}`);
      return "Placeholder: Mistral reply failed - API Error";
    }

    const data = await res.json();
    const reply: string | undefined = data.choices?.[0]?.message?.content;
    if (!reply) {
      return "Placeholder: Mistral reply failed - Reply undefined";
    }
    return reply.slice(0, MAX_CONTENT_LENGTH);
  } catch (err) {
    console.error("Mistral request failed:", err);
    return "Placeholder: Mistral reply failed - Error";
  }
}

export default {
  // Called by the Flutter app via supabase.functions.invoke, which sends the
  // user's JWT on the Authorization header.
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    
    const userId = ctx.userClaims?.id;
    if (!userId) {
      return Response.json({ error: "Unauthorized" }, { status: 401 });
    }

    const { chat_id } = await req.json();
    if (typeof chat_id !== "string" || chat_id.length === 0) {
      return Response.json({ error: "chat_id is required" }, { status: 400 });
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

    // Recent history for this chat, oldest first. Includes the user message
    // the client just inserted.
    const { data: historyRows, error: historyError } = await ctx.supabase
      .from("messages")
      .select("role, content")
      .eq("chat_id", chat_id)
      .order("created_at", { ascending: false })
      .limit(HISTORY_LIMIT);
    if (historyError) throw historyError;
    const history = (historyRows ?? []).reverse();

    const reply = await mistralReply(history);

    // ctx.supabaseAdmin bypasses RLS, which the schema requires for
    // assistant messages (clients may only insert role = 'user', and
    // assistant rows must have profile_id = null).
    const { data: message, error: insertError } = await ctx.supabaseAdmin
      .from("messages")
      .insert({ chat_id, profile_id: null, role: "assistant", content: reply })
      .select("id, chat_id, role, content, created_at")
      .single();
    if (insertError) throw insertError;

    // The client also receives this row via its realtime stream on `messages`.
    return Response.json({ message });
  }),
};

/* To invoke locally:

  1. Run `supabase start`
  2. Make an HTTP request with a user JWT:

  curl -i --location --request POST 'http://127.0.0.1:54321/functions/v1/ai-chat' \
    --header 'apiKey: sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH' \
    --header 'Authorization: Bearer <user-access-token>' \
    --data '{"chat_id":"<chat-uuid>"}'

*/
