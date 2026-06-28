import type { GoogleCalendarClient } from "./google_calendar_client.ts";
import type { CalendarSyncRequest, CalendarSyncResponse } from "./types.ts";

export async function handleCalendarSync(
  request: CalendarSyncRequest,
  google: GoogleCalendarClient,
): Promise<CalendarSyncResponse> {
  try {
    if (request.operation === "create") {
      const result = await google.createEvent(request.card);
      return { ok: true, googleEventId: result.id, updated: result.updated };
    }
    if (request.operation === "update") {
      const result = await google.updateEvent(request.card);
      return { ok: true, googleEventId: result.id, updated: result.updated };
    }
    await google.deleteEvent(request.card);
    return { ok: true, googleEventId: request.card.googleEventId };
  } catch (error) {
    return {
      ok: false,
      errorMessage: error instanceof Error ? error.message : "Calendar sync failed",
    };
  }
}

if (import.meta.main) {
  Deno.serve(async (request) => {
    if (request.method !== "POST") {
      return Response.json({ ok: false, errorMessage: "POST required" }, { status: 405 });
    }

    return Response.json({
      ok: false,
      errorMessage: "Google Calendar client binding is missing",
    });
  });
}
