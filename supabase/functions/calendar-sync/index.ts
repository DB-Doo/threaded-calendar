import type { GoogleCalendarClient } from "./google_calendar_client.ts";
import type { CalendarSyncCard } from "./types.ts";
import type { CalendarSyncRequest, CalendarSyncResponse } from "./types.ts";

export async function handleCalendarSync(
  request: CalendarSyncRequest,
  google: GoogleCalendarClient,
): Promise<CalendarSyncResponse> {
  try {
    const validationError = validateRequest(request);
    if (validationError != null) {
      return { ok: false, errorMessage: validationError };
    }

    switch (request.operation) {
      case "create": {
        const result = await google.createEvent(request.card);
        return { ok: true, googleEventId: result.id, updated: result.updated };
      }
      case "update": {
        if (!request.card.googleEventId?.trim()) {
          return {
            ok: false,
            errorMessage: "googleEventId is required for update",
          };
        }
        const result = await google.updateEvent(request.card);
        return { ok: true, googleEventId: result.id, updated: result.updated };
      }
      case "delete": {
        if (!request.card.googleEventId?.trim()) {
          return {
            ok: false,
            errorMessage: "googleEventId is required for delete",
          };
        }
        await google.deleteEvent(request.card);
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
  if (request.method !== "POST") {
    return Response.json({ ok: false, errorMessage: "POST required" }, {
      status: 405,
    });
  }

  let body: CalendarSyncRequest;
  try {
    body = await request.json();
  } catch (_) {
    return Response.json({ ok: false, errorMessage: "Invalid JSON body" }, {
      status: 400,
    });
  }

  return Response.json(await handleCalendarSync(body, google));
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

if (import.meta.main) {
  Deno.serve((request) => handleCalendarSyncHttpRequest(request));
}
