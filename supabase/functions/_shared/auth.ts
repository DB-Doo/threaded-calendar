export type SupabaseUserContext = {
  userId: string;
};

export const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers":
    "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
};

export function contextFromAuthorization(
  authorization: string | null,
): SupabaseUserContext | null {
  if (authorization == null || !authorization.startsWith("Bearer ")) {
    return null;
  }

  const token = authorization.substring("Bearer ".length);
  const parts = token.split(".");
  if (parts.length !== 3) {
    return null;
  }

  try {
    const payload = JSON.parse(base64UrlDecode(parts[1])) as { sub?: unknown };
    return typeof payload.sub === "string" && payload.sub.trim().length > 0
      ? { userId: payload.sub.trim() }
      : null;
  } catch (_) {
    return null;
  }
}

export function jsonResponse(body: unknown, init: ResponseInit = {}): Response {
  return Response.json(body, {
    ...init,
    headers: { ...corsHeaders, ...init.headers },
  });
}

function base64UrlDecode(value: string): string {
  const padded = value.padEnd(value.length + (4 - value.length % 4) % 4, "=");
  return atob(padded.replaceAll("-", "+").replaceAll("_", "/"));
}
