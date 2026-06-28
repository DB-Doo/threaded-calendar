import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/data/supabase_calendar_repository.dart';

void main() {
  test('card row maps to timeline card', () {
    final card = SupabaseCalendarMapper.cardFromRow({
      'id': 'card-1',
      'thread_id': 'thread-1',
      'title': 'Supplier quote',
      'notes': 'Call before signing',
      'kind': 'event',
      'starts_at': '2026-05-19T10:00:00.000Z',
      'ends_at': '2026-05-19T11:00:00.000Z',
      'sync_status': 'synced',
      'google_calendar_id': 'primary',
      'google_event_id': 'google-1',
    });

    expect(card.id, 'card-1');
    expect(card.title, 'Supplier quote');
    expect(card.googleEventId, 'google-1');
  });
}
