import type { CalendarSyncCard, CalendarSyncContext } from "./types.ts";

export type GoogleCalendarWriteResult = {
  id: string;
  updated: string;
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
};
