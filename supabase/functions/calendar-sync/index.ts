import type { GoogleCalendarClient } from "./google_calendar_client.ts";
import type { CalendarSyncCard } from "./types.ts";
import type {
  CalendarSyncContext,
  CalendarSyncRequest,
  CalendarSyncResponse,
} from "./types.ts";

const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers":
    "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
};

export async function handleCalendarSync(
  request: CalendarSyncRequest,
  google: GoogleCalendarClient,
  context: CalendarSyncContext = { userId: "local-test-user" },
): Promise<CalendarSyncResponse> {
  try {
    const validationError = validateRequest(request);
    if (validationError != null) {
      return { ok: false, errorMessage: validationError };
    }

    switch (request.operation) {
      case "create": {
        const result = await google.createEvent(request.card, context);
        return { ok: true, googleEventId: result.id, updated: result.updated };
      }
      case "update": {
        if (!request.card.googleEventId?.trim()) {
          return {
            ok: false,
            errorMessage: "googleEventId is required for update",
          };
        }
        const result = await google.updateEvent(request.card, context);
        return { ok: true, googleEventId: result.id, updated: result.updated };
      }
      case "delete": {
        if (!request.card.googleEventId?.trim()) {
          return {
            ok: false,
            errorMessage: "googleEventId is required for delete",
          };
        }
        await google.deleteEvent(request.card, context);
        return { ok: true, googleEventId: request.card.googleEventId };
      }
      default:
        return {
          ok: false,
          errorMessage: "Unsupported calendar operation",
        };
    }
  } catch (error) {
    return {
      ok: false,
      errorMessage: error instanceof Error
        ? error.message
        : "Calendar sync failed",
    };
  }
}

export async function handleCalendarSyncHttpRequest(
  request: Request,
  google: GoogleCalendarClient = missingGoogleCalendarClient,
): Promise<Response> {
  if (request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }

  if (request.method !== "POST") {
    return jsonResponse({ ok: false, errorMessage: "POST required" }, {
      status: 405,
    });
  }

  const context = contextFromAuthorization(
    request.headers.get("authorization"),
  );
  if (context == null) {
    return jsonResponse(
      { ok: false, errorMessage: "Authenticated user is required" },
      { status: 401 },
    );
  }

  let body: CalendarSyncRequest;
  try {
    body = await request.json();
  } catch (_) {
    return jsonResponse({ ok: false, errorMessage: "Invalid JSON body" }, {
      status: 400,
    });
  }

  return jsonResponse(await handleCalendarSync(body, google, context));
}

function validateRequest(request: CalendarSyncRequest): string | null {
  if (
    request.operation !== "create" &&
    request.operation !== "update" &&
    request.operation !== "delete"
  ) {
    return "Unsupported calendar operation";
  }

  if (!isCalendarSyncCard(request.card)) {
    return "Calendar sync card is required";
  }

  for (
    const field of [
      "id",
      "threadId",
      "title",
      "startsAt",
      "endsAt",
      "googleCalendarId",
    ] as const
  ) {
    if (!request.card[field].trim()) {
      return `${field} is required`;
    }
  }

  if (Number.isNaN(Date.parse(request.card.startsAt))) {
    return "startsAt must be a valid timestamp";
  }
  if (Number.isNaN(Date.parse(request.card.endsAt))) {
    return "endsAt must be a valid timestamp";
  }

  return null;
}

function isCalendarSyncCard(value: unknown): value is CalendarSyncCard {
  if (value == null || typeof value !== "object") {
    return false;
  }

  const card = value as Partial<Record<keyof CalendarSyncCard, unknown>>;
  return typeof card.id === "string" &&
    typeof card.threadId === "string" &&
    typeof card.title === "string" &&
    typeof card.startsAt === "string" &&
    typeof card.endsAt === "string" &&
    typeof card.googleCalendarId === "string" &&
    (card.googleEventId == null || typeof card.googleEventId === "string");
}

const missingGoogleCalendarClient: GoogleCalendarClient = {
  createEvent: () => missingGoogleBinding(),
  updateEvent: () => missingGoogleBinding(),
  deleteEvent: () => missingGoogleBinding(),
};

function missingGoogleBinding(): never {
  throw new Error("Google Calendar client binding is missing");
}

function jsonResponse(body: unknown, init: ResponseInit = {}): Response {
  return Response.json(body, {
    ...init,
    headers: { ...corsHeaders, ...init.headers },
  });
}

function contextFromAuthorization(
  authorization: string | null,
): CalendarSyncContext | null {
  if (authorization == null || !authorization.startsWith("Bearer ")) {
    return null;
  }

  const token = authorization.substring("Bearer ".length);
  const parts = token.split(".");
  if (parts.length < 2) {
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

function base64UrlDecode(value: string): string {
  const padded = value.padEnd(value.length + (4 - value.length % 4) % 4, "=");
  return atob(padded.replaceAll("-", "+").replaceAll("_", "/"));
}

if (import.meta.main) {
  Deno.serve((request) => handleCalendarSyncHttpRequest(request));
}
