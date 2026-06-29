export type CalendarOperation = "create" | "update" | "delete" | "import";
export type CalendarWriteOperation = Exclude<CalendarOperation, "import">;

export type CalendarSyncCard = {
  id: string;
  threadId: string;
  title: string;
  startsAt: string;
  endsAt: string;
  googleCalendarId: string;
  googleEventId?: string;
  notes?: string | null;
};

export type CalendarWriteRequest = {
  operation: CalendarWriteOperation;
  card: CalendarSyncCard;
};

export type CalendarImportRequest = {
  operation: "import";
  startsAt: string;
  endsAt: string;
  syncToken?: string;
};

export type CalendarSyncRequest =
  | CalendarWriteRequest
  | CalendarImportRequest;

export type CalendarSyncContext = {
  userId: string;
};

export type CalendarImportedEvent = {
  googleCalendarId: string;
  googleEventId: string;
  title?: string;
  startsAt?: string;
  endsAt?: string;
  notes?: string;
  status?: "confirmed" | "cancelled";
  updated?: string;
};

export type CalendarSyncResponse = {
  ok: boolean;
  googleEventId?: string;
  updated?: string;
  events?: CalendarImportedEvent[];
  syncToken?: string;
  contextUserId?: string;
  errorMessage?: string;
};
