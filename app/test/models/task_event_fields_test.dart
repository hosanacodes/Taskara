import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/models/task.dart';

void main() {
  test('json with none of the event keys is a plain task', () {
    final task = Task.fromJson({
      'id': 't',
      'user_id': 'u',
      'title': 'Pack',
      'created_at': '2027-03-01T08:00:00.000Z',
      'updated_at': '2027-03-01T08:00:00.000Z',
    });

    expect(task.kind, 'task');
    expect(task.isEvent, isFalse);
    expect(task.endAt, isNull);
    expect(task.eventAllDay, isFalse);
    expect(task.location, isNull);
  });

  test('an event keeps its four fields through json', () {
    final event = Task(
      id: 't',
      userId: 'u',
      title: 'Book fair',
      status: 'pending',
      priority: 'medium',
      kind: 'event',
      dueAt: DateTime(2027, 3, 5, 9),
      endAt: DateTime(2027, 3, 5, 10, 30),
      eventAllDay: true,
      location: 'Library',
      isRecurring: false,
      createdAt: DateTime(2027, 3, 1),
      updatedAt: DateTime(2027, 3, 1),
    );

    final json = event.toJson();
    final read = Task.fromJson(json);

    expect(json['end_at'], endsWith('Z'));
    expect(read.kind, 'event');
    expect(read.isEvent, isTrue);
    expect(read.endAt!.isAtSameMomentAs(event.endAt!), isTrue);
    expect(read.eventAllDay, isTrue);
    expect(read.location, 'Library');
  });

  Task make({
    String kind = 'event',
    DateTime? dueAt,
    DateTime? endAt,
    bool eventAllDay = false,
  }) {
    return Task(
      id: 't',
      userId: 'u',
      title: 'Book fair',
      status: 'pending',
      priority: 'medium',
      kind: kind,
      dueAt: dueAt,
      endAt: endAt,
      eventAllDay: eventAllDay,
      isRecurring: false,
      createdAt: DateTime(2020),
      updatedAt: DateTime(2020),
    );
  }

  test('an event past its start, or past its end, is not overdue', () {
    final now = DateTime.now();
    final started = now.subtract(const Duration(hours: 1));
    final lastYear = DateTime(now.year - 1, 3, 5);

    expect(
      make(dueAt: started, endAt: now.add(const Duration(hours: 1))).isOverdue,
      isFalse,
    );
    expect(make(dueAt: lastYear, endAt: started).isOverdue, isFalse);
    expect(
      make(dueAt: lastYear, endAt: lastYear, eventAllDay: true).isOverdue,
      isFalse,
    );
    expect(make(kind: 'task', dueAt: started).isOverdue, isTrue);
  });

  group('hasEnded', () {
    test('a timed event has ended from its end on', () {
      final event = make(
        dueAt: DateTime(2027, 3, 5, 9),
        endAt: DateTime(2027, 3, 5, 10, 30),
      );

      expect(event.hasEnded(DateTime(2027, 3, 5, 10, 29)), isFalse);
      expect(event.hasEnded(DateTime(2027, 3, 5, 10, 30)), isTrue);
    });

    test('a timed event with no end goes by its start', () {
      final event = make(dueAt: DateTime(2027, 3, 5, 9));

      expect(event.hasEnded(DateTime(2027, 3, 5, 8, 59)), isFalse);
      expect(event.hasEnded(DateTime(2027, 3, 5, 9)), isTrue);
    });

    test('a two-day all-day event has ended once its last day has', () {
      final event = make(
        dueAt: DateTime(2027, 3, 5),
        endAt: DateTime(2027, 3, 6),
        eventAllDay: true,
      );

      expect(event.hasEnded(DateTime(2027, 3, 6, 23, 59)), isFalse);
      expect(event.hasEnded(DateTime(2027, 3, 7)), isTrue);
    });

    test('a task never has', () {
      final task = make(kind: 'task', dueAt: DateTime(2020, 3, 5, 9));

      expect(task.hasEnded(DateTime(2027)), isFalse);
    });
  });

  test('isAllDay follows eventAllDay for an event, midnight for a task', () {
    final midnight = DateTime(2027, 3, 5);
    final morning = DateTime(2027, 3, 5, 9);

    expect(make(dueAt: midnight, eventAllDay: true).isAllDay, isTrue);
    expect(make(dueAt: midnight).isAllDay, isFalse);
    expect(make(kind: 'task', dueAt: midnight).isAllDay, isTrue);
    expect(make(kind: 'task', dueAt: morning).isAllDay, isFalse);
  });
}
