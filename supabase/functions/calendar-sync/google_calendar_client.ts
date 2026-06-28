import type { CalendarSyncCard } from "./types.ts";

export type GoogleCalendarWriteResult = {
  id: string;
  updated: string;
};

export type GoogleCalendarClient = {
  createEvent(card: CalendarSyncCard): Promise<GoogleCalendarWriteResult>;
  updateEvent(card: CalendarSyncCard): Promise<GoogleCalendarWriteResult>;
  deleteEvent(card: CalendarSyncCard): Promise<void>;
};
