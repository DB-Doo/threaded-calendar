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
  nextPageToken?: string;
};

type GoogleEventDate = {
  date?: string;
  dateTime?: string;
};

type GoogleEvent = {
  id?: string;
  status?: string;
  summary?: string;
  description?: string;
  start?: GoogleEventDate;
  end?: GoogleEventDate;
  updated?: string;
};

type GoogleEventsResponse = {
  items?: GoogleEvent[];
  nextPageToken?: string;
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
        method: "PATCH",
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
      { acceptedStatuses: [404, 410] },
    );
  }

  async importEvents(
    request: CalendarImportRequest,
    context: CalendarSyncContext,
  ): Promise<GoogleCalendarImportResult> {
    const ownedCalendarIds = await this.#ownedCalendarIds(context);

    const events: CalendarImportedEvent[] = [];
    let syncToken: string | undefined;
    const importSingleCalendar = ownedCalendarIds.length === 1;
    const includeSyncToken = importSingleCalendar &&
      request.syncToken?.trim();

    for (const calendarId of ownedCalendarIds) {
      const result = await this.#eventsForCalendar(context, {
        calendarId,
        request,
        includeSyncToken: Boolean(includeSyncToken),
      });
      events.push(...result.events);
      if (importSingleCalendar && result.syncToken?.trim()) {
        syncToken = result.syncToken;
      }
    }

    const result: GoogleCalendarImportResult = {
      events,
      contextUserId: context.userId,
    };
    if (importSingleCalendar && syncToken?.trim()) {
      result.syncToken = syncToken;
    }
    return result;
  }

  async #ownedCalendarIds(
    context: CalendarSyncContext,
  ): Promise<string[]> {
    const calendarIds: string[] = [];
    const url = new URL(`${googleCalendarBaseUrl}/users/me/calendarList`);

    while (true) {
      const calendarListResponse = await this.#request(
        context,
        url.toString(),
        { method: "GET" },
        "calendar list",
      );
      const calendarList = await calendarListResponse
        .json() as GoogleCalendarListResponse;
      calendarIds.push(
        ...(calendarList.items ?? [])
          .filter((calendar) => calendar.accessRole === "owner")
          .map((calendar) => calendar.id)
          .filter((calendarId): calendarId is string =>
            typeof calendarId === "string" && calendarId.trim().length > 0
          ),
      );

      if (!calendarList.nextPageToken?.trim()) {
        break;
      }
      url.searchParams.set("pageToken", calendarList.nextPageToken);
    }

    return calendarIds;
  }

  async #eventsForCalendar(
    context: CalendarSyncContext,
    options: {
      calendarId: string;
      request: CalendarImportRequest;
      includeSyncToken: boolean;
    },
  ): Promise<{ events: CalendarImportedEvent[]; syncToken?: string }> {
    let url = eventsImportUrl(options);
    let usingSyncToken = options.includeSyncToken;

    const events: CalendarImportedEvent[] = [];
    let syncToken: string | undefined;

    while (true) {
      const eventsResponse = await this.#request(
        context,
        url.toString(),
        { method: "GET" },
        "event import",
        usingSyncToken ? { acceptedStatuses: [410] } : {},
      );
      if (eventsResponse.status === 410 && usingSyncToken) {
        events.length = 0;
        syncToken = undefined;
        url = eventsImportUrl({ ...options, includeSyncToken: false });
        usingSyncToken = false;
        continue;
      }
      const body = await eventsResponse.json() as GoogleEventsResponse;
      for (const googleEvent of body.items ?? []) {
        const mapped = toImportedEvent(options.calendarId, googleEvent);
        if (mapped != null) {
          events.push(mapped);
        }
      }

      const nextPageToken = body.nextPageToken?.trim();
      if (!nextPageToken) {
        if (body.nextSyncToken?.trim()) {
          syncToken = body.nextSyncToken;
        }
        break;
      }
      url.searchParams.set("pageToken", nextPageToken);
    }

    return { events, syncToken };
  }

  async #request(
    context: CalendarSyncContext,
    url: string,
    init: RequestInit,
    operation: string,
    options: { acceptedStatuses?: number[] } = {},
  ): Promise<Response> {
    const accessToken = await this.#accessTokenProvider.accessTokenFor(
      context.userId,
    );
    const headers = new Headers(init.headers);
    headers.set("authorization", `Bearer ${accessToken}`);

    const response = await this.#fetch(url, { ...init, headers });
    if (options.acceptedStatuses?.includes(response.status)) {
      return response;
    }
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
  const body: {
    summary: string;
    start: { dateTime: string };
    end: { dateTime: string };
    description?: string;
  } = {
    summary: card.title,
    start: { dateTime: card.startsAt },
    end: { dateTime: card.endsAt },
  };
  if (Object.hasOwn(card, "notes")) {
    body.description = card.notes == null ? "" : card.notes;
  }
  return body;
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
  if (typeof googleEvent.id !== "string") {
    return null;
  }

  if (googleEvent.status === "cancelled") {
    const event: CalendarImportedEvent = {
      googleCalendarId,
      googleEventId: googleEvent.id,
      status: "cancelled",
    };
    if (googleEvent.updated?.trim()) {
      event.updated = googleEvent.updated;
    }
    return event;
  }

  if (!googleEvent.start || !googleEvent.end) {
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

function eventsImportUrl(options: {
  calendarId: string;
  request: CalendarImportRequest;
  includeSyncToken: boolean;
}): URL {
  const url = new URL(
    `${googleCalendarBaseUrl}/calendars/${
      encodeURIComponent(options.calendarId)
    }/events`,
  );
  url.searchParams.set("singleEvents", "true");
  url.searchParams.set("showDeleted", "true");
  if (options.includeSyncToken) {
    url.searchParams.set("syncToken", options.request.syncToken!.trim());
  } else {
    url.searchParams.set("timeMin", options.request.startsAt);
    url.searchParams.set("timeMax", options.request.endsAt);
  }
  return url;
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
