import type { GoogleCalendarClient } from "./google_calendar_client.ts";
import type { CalendarSyncRequest, CalendarSyncResponse } from "./types.ts";

export async function handleCalendarSync(
  request: CalendarSyncRequest,
  google: GoogleCalendarClient,
): Promise<CalendarSyncResponse> {
  try {
    switch (request.operation) {
      case "create": {
        const result = await google.createEvent(request.card);
        return { ok: true, googleEventId: result.id, updated: result.updated };
      }
      case "update": {
        if (!request.card?.googleEventId?.trim()) {
          return {
            ok: false,
            errorMessage: "googleEventId is required for update",
          };
        }
        const result = await google.updateEvent(request.card);
        return { ok: true, googleEventId: result.id, updated: result.updated };
      }
      case "delete": {
        if (!request.card?.googleEventId?.trim()) {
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

if (import.meta.main) {
  Deno.serve(async (request) => {
    if (request.method !== "POST") {
      return Response.json({ ok: false, errorMessage: "POST required" }, {
        status: 405,
      });
    }

    return Response.json({
      ok: false,
      errorMessage: "Google Calendar client binding is missing",
    }, {
      status: 501,
    });
  });
}
