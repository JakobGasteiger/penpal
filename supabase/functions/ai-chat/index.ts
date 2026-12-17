// Follow this setup guide to integrate the Deno language server with your editor:
// https://deno.land/manual/getting_started/setup_your_environment
// This enables autocomplete, go to definition, etc.

// Setup type definitions for built-in Supabase Runtime APIs
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";

// Matches the messages.content varchar(500) column
const MAX_CONTENT_LENGTH = 500;
// How many recent messages are loaded as conversation context
const HISTORY_LIMIT = 20;

// Placeholder for the Mistral reply. Swap this block for a call to
// https://api.mistral.ai/v1/chat/completions with MISTRAL_API_KEY once ready.
function placeholderReply(history: { role: string; content: string }[]): string {
  const lastUserMessage = [...history].reverse().find((m) => m.role === "user");
  return `Placeholder AI reply to: ${lastUserMessage?.content ?? ""}`.slice(
    0,
    MAX_CONTENT_LENGTH,
  );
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

    const reply = placeholderReply(history);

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
