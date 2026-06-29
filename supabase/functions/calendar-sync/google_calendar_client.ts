import type {
  CalendarImportedEvent,
  CalendarImportRequest,
  CalendarSyncCard,
  CalendarSyncContext,
} from "./types.ts";

export type GoogleCalendarWriteResult = {
  id: string;
  updated: string;
};

export type GoogleCalendarImportResult = {
  events: CalendarImportedEvent[];
  syncToken?: string;
  contextUserId?: string;
};

export type GoogleCalendarClient = {
  createEvent(
    card: CalendarSyncCard,
    context: CalendarSyncContext,
  ): Promise<GoogleCalendarWriteResult>;
  updateEvent(
    card: CalendarSyncCard,
    context: CalendarSyncContext,
  ): Promise<GoogleCalendarWriteResult>;
  deleteEvent(
    card: CalendarSyncCard,
    context: CalendarSyncContext,
  ): Promise<void>;
  importEvents(
    request: CalendarImportRequest,
    context: CalendarSyncContext,
  ): Promise<GoogleCalendarImportResult>;
};

export type AccessTokenProvider = {
  accessTokenFor(userId: string): Promise<string>;
};

type FetchLike = typeof fetch;

type GoogleCalendarRestClientOptions = {
  accessTokenProvider: AccessTokenProvider;
  fetch?: FetchLike;
};

type GoogleCalendarListResponse = {
  items?: Array<{
    id?: string;
    accessRole?: string;
  }>;
};

type GoogleEventDate = {
  date?: string;
  dateTime?: string;
};

type GoogleEvent = {
  id?: string;
  summary?: string;
  description?: string;
  start?: GoogleEventDate;
  end?: GoogleEventDate;
  updated?: string;
};

type GoogleEventsResponse = {
  items?: GoogleEvent[];
  nextSyncToken?: string;
};

type GoogleWriteResponse = {
  id?: string;
  updated?: string;
};

const googleCalendarBaseUrl = "https://www.googleapis.com/calendar/v3";

export class GoogleCalendarRestClient implements GoogleCalendarClient {
  readonly #accessTokenProvider: AccessTokenProvider;
  readonly #fetch: FetchLike;

  constructor(options: GoogleCalendarRestClientOptions) {
    this.#accessTokenProvider = options.accessTokenProvider;
    this.#fetch = options.fetch ?? fetch;
  }

  async createEvent(
    card: CalendarSyncCard,
    context: CalendarSyncContext,
  ): Promise<GoogleCalendarWriteResult> {
    const response = await this.#request(
      context,
      `${googleCalendarBaseUrl}/calendars/${
        encodeURIComponent(card.googleCalendarId)
      }/events`,
      {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify(toGoogleEventBody(card)),
      },
      "create",
    );
    const body = await response.json() as GoogleWriteResponse;
    return writeResultFromResponse(body);
  }

  async updateEvent(
    card: CalendarSyncCard,
    context: CalendarSyncContext,
  ): Promise<GoogleCalendarWriteResult> {
    const googleEventId = requiredGoogleEventId(card, "update");
    const response = await this.#request(
      context,
      `${googleCalendarBaseUrl}/calendars/${
        encodeURIComponent(card.googleCalendarId)
      }/events/${encodeURIComponent(googleEventId)}`,
      {
        method: "PUT",
        headers: { "content-type": "application/json" },
        body: JSON.stringify(toGoogleEventBody(card)),
      },
      "update",
    );
    const body = await response.json() as GoogleWriteResponse;
    return writeResultFromResponse(body);
  }

  async deleteEvent(
    card: CalendarSyncCard,
    context: CalendarSyncContext,
  ): Promise<void> {
    const googleEventId = requiredGoogleEventId(card, "delete");
    await this.#request(
      context,
      `${googleCalendarBaseUrl}/calendars/${
        encodeURIComponent(card.googleCalendarId)
      }/events/${encodeURIComponent(googleEventId)}`,
      { method: "DELETE" },
      "delete",
    );
  }

  async importEvents(
    request: CalendarImportRequest,
    context: CalendarSyncContext,
  ): Promise<GoogleCalendarImportResult> {
    const calendarListResponse = await this.#request(
      context,
      `${googleCalendarBaseUrl}/users/me/calendarList`,
      { method: "GET" },
      "calendar list",
    );
    const calendarList = await calendarListResponse
      .json() as GoogleCalendarListResponse;
    const ownedCalendarIds = (calendarList.items ?? [])
      .filter((calendar) => calendar.accessRole === "owner")
      .map((calendar) => calendar.id)
      .filter((calendarId): calendarId is string =>
        typeof calendarId === "string" && calendarId.trim().length > 0
      );

    const events: CalendarImportedEvent[] = [];
    let syncToken: string | undefined;
    const includeSyncToken = ownedCalendarIds.length === 1 &&
      request.syncToken?.trim();

    for (const calendarId of ownedCalendarIds) {
      const url = new URL(
        `${googleCalendarBaseUrl}/calendars/${
          encodeURIComponent(calendarId)
        }/events`,
      );
      url.searchParams.set("singleEvents", "true");
      url.searchParams.set("timeMin", request.startsAt);
      url.searchParams.set("timeMax", request.endsAt);
      if (includeSyncToken) {
        url.searchParams.set("syncToken", request.syncToken!.trim());
      }

      const eventsResponse = await this.#request(
        context,
        url.toString(),
        { method: "GET" },
        "event import",
      );
      const body = await eventsResponse.json() as GoogleEventsResponse;
      if (body.nextSyncToken?.trim()) {
        syncToken = body.nextSyncToken;
      }
      for (const googleEvent of body.items ?? []) {
        const mapped = toImportedEvent(calendarId, googleEvent);
        if (mapped != null) {
          events.push(mapped);
        }
      }
    }

    return { events, syncToken, contextUserId: context.userId };
  }

  async #request(
    context: CalendarSyncContext,
    url: string,
    init: RequestInit,
    operation: string,
  ): Promise<Response> {
    const accessToken = await this.#accessTokenProvider.accessTokenFor(
      context.userId,
    );
    const headers = new Headers(init.headers);
    headers.set("authorization", `Bearer ${accessToken}`);

    const response = await this.#fetch(url, { ...init, headers });
    if (!response.ok) {
      const body = await response.text();
      throw new Error(
        `Google Calendar API ${operation} failed (${response.status}): ${
          body || response.statusText
        }`,
      );
    }
    return response;
  }
}

function toGoogleEventBody(card: CalendarSyncCard): unknown {
  return {
    summary: card.title,
    start: { dateTime: card.startsAt },
    end: { dateTime: card.endsAt },
  };
}

function writeResultFromResponse(
  body: GoogleWriteResponse,
): GoogleCalendarWriteResult {
  if (typeof body.id !== "string" || !body.id.trim()) {
    throw new Error("Google Calendar response missing event id");
  }
  return {
    id: body.id,
    updated: body.updated ?? "",
  };
}

function requiredGoogleEventId(
  card: CalendarSyncCard,
  operation: "update" | "delete",
): string {
  const googleEventId = card.googleEventId?.trim();
  if (!googleEventId) {
    throw new Error(`googleEventId is required for ${operation}`);
  }
  return googleEventId;
}

function toImportedEvent(
  googleCalendarId: string,
  googleEvent: GoogleEvent,
): CalendarImportedEvent | null {
  if (
    typeof googleEvent.id !== "string" || !googleEvent.start ||
    !googleEvent.end
  ) {
    return null;
  }
  const startsAt = timestampFromGoogleEventDate(googleEvent.start, "start");
  const endsAt = timestampFromGoogleEventDate(googleEvent.end, "end");
  if (startsAt == null || endsAt == null) {
    return null;
  }

  const event: CalendarImportedEvent = {
    googleCalendarId,
    googleEventId: googleEvent.id,
    title: googleEvent.summary?.trim() || "Untitled event",
    startsAt,
    endsAt,
  };
  if (googleEvent.description?.trim()) {
    event.notes = googleEvent.description;
  }
  if (googleEvent.updated?.trim()) {
    event.updated = googleEvent.updated;
  }
  return event;
}

function timestampFromGoogleEventDate(
  date: GoogleEventDate,
  boundary: "start" | "end",
): string | null {
  if (date.dateTime) {
    return date.dateTime;
  }
  if (!date.date) {
    return null;
  }
  if (boundary === "start") {
    return `${date.date}T00:00:00.000Z`;
  }

  const exclusiveEnd = parseDateOnlyUtc(date.date);
  if (exclusiveEnd == null) {
    return null;
  }
  return new Date(exclusiveEnd.getTime() - 1000).toISOString();
}

function parseDateOnlyUtc(date: string): Date | null {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(date);
  if (match == null) {
    return null;
  }
  const [, year, month, day] = match;
  return new Date(
    Date.UTC(Number(year), Number(month) - 1, Number(day), 0, 0, 0, 0),
  );
}
