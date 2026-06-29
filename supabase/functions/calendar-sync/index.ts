import {
  type GoogleCalendarClient,
  GoogleCalendarRestClient,
} from "./google_calendar_client.ts";
import {
  contextFromAuthorization,
  corsHeaders,
  jsonResponse,
} from "../_shared/auth.ts";
import { supabaseGoogleTokenStore } from "../_shared/google_tokens.ts";
import type { CalendarSyncCard } from "./types.ts";
import type {
  CalendarSyncContext,
  CalendarSyncRequest,
  CalendarSyncResponse,
} from "./types.ts";

const googleReconnectError =
  "Google Calendar connection unavailable; reconnect Google Calendar";

export async function handleCalendarSync(
  request: CalendarSyncRequest,
  google: GoogleCalendarClient,
  context: CalendarSyncContext,
): Promise<CalendarSyncResponse> {
  try {
    const validationError = validateRequest(request);
    if (validationError != null) {
      return { ok: false, errorMessage: validationError };
    }

    switch (request.operation) {
      case "import": {
        const result = await google.importEvents(request, context);
        return {
          ok: true,
          events: result.events,
          syncToken: result.syncToken,
          contextUserId: result.contextUserId,
        };
      }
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
  google: GoogleCalendarClient = defaultGoogleCalendarClient,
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
    request.operation !== "delete" &&
    request.operation !== "import"
  ) {
    return "Unsupported calendar operation";
  }

  if (request.operation === "import") {
    if (
      typeof request.startsAt !== "string" ||
      Number.isNaN(Date.parse(request.startsAt))
    ) {
      return "startsAt must be a valid timestamp";
    }
    if (
      typeof request.endsAt !== "string" ||
      Number.isNaN(Date.parse(request.endsAt))
    ) {
      return "endsAt must be a valid timestamp";
    }
    return null;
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
    (card.googleEventId == null || typeof card.googleEventId === "string") &&
    (card.notes == null || typeof card.notes === "string");
}

const defaultGoogleCalendarClient: GoogleCalendarClient =
  new GoogleCalendarRestClient({
    accessTokenProvider: {
      async accessTokenFor(userId) {
        let tokenStore: ReturnType<typeof supabaseGoogleTokenStore>;
        try {
          tokenStore = supabaseGoogleTokenStore();
        } catch (_) {
          throw new Error(googleReconnectError);
        }

        const tokenSet = await tokenStore.load(userId);
        if (tokenSet?.accessToken?.trim()) {
          return tokenSet.accessToken;
        }

        throw new Error(googleReconnectError);
      },
    },
  });

if (import.meta.main) {
  Deno.serve((request) => handleCalendarSyncHttpRequest(request));
}
