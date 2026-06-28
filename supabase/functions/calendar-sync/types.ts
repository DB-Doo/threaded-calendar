export type CalendarOperation = "create" | "update" | "delete";

export type CalendarSyncCard = {
  id: string;
  threadId: string;
  title: string;
  startsAt: string;
  endsAt: string;
  googleCalendarId: string;
  googleEventId?: string;
};

export type CalendarSyncRequest = {
  operation: CalendarOperation;
  card: CalendarSyncCard;
};

export type CalendarSyncContext = {
  userId: string;
};

export type CalendarSyncResponse = {
  ok: boolean;
  googleEventId?: string;
  updated?: string;
  errorMessage?: string;
};
