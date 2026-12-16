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
}
