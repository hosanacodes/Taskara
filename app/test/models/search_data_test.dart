import 'package:flutter_test/flutter_test.dart';
import 'package:taskara/models/calendar_data.dart' show eventFirstEntry;
import 'package:taskara/models/search_data.dart';
import 'package:taskara/models/task.dart';

/// Monday 15 June 2026, 14:30 local.
final now = DateTime(2026, 6, 15, 14, 30);

/// Local time [days] from today; midnight unless a time is given.
DateTime day(int days, [int hour = 0, int minute = 0]) =>
    DateTime(now.year, now.month, now.day + days, hour, minute);

/// The categories that still exist.
const live = {'work', 'home'};

Task task(
  String id, {
  String? title,
  String status = 'pending',
  String priority = 'medium',
  String? categoryId,
  DateTime? dueAt,
  DateTime? createdAt,
  String kind = 'task',
}) {
  final created = createdAt ?? day(-30);
  return Task(
    id: id,
    userId: 'user',
    title: title ?? id,
    status: status,
    priority: priority,
    kind: kind,
    categoryId: categoryId,
    dueAt: dueAt,
    isRecurring: false,
    createdAt: created,
    updatedAt: created,
  );
}

List<String> ids(List<Task> tasks) => [for (final t in tasks) t.id];

List<String> search(List<Task> tasks, SearchCriteria criteria) =>
    ids(searchResults(tasks, criteria, live, now: now));

void main() {
  group('searchCounts', () {
    test('counts nothing for no tasks, with every live category at 0', () {
      final counts = searchCounts(const [], live);

      expect(counts.all, 0);
      expect(counts.pending, 0);
      expect(counts.ongoing, 0);
      expect(counts.done, 0);
      expect(counts.noCategory, 0);
      expect(counts.byCategory, {'work': 0, 'home': 0});
    });

    test('counts by status and by category', () {
      final counts = searchCounts([
        task('a', categoryId: 'work'),
        task('b', categoryId: 'work', status: 'ongoing'),
        task('c', categoryId: 'home', status: 'done'),
        task('d', categoryId: 'home', status: 'done'),
        task('e'),
      ], live);

      expect(counts.pending, 2);
      expect(counts.ongoing, 1);
      expect(counts.done, 2);
      expect(counts.all, 5);
      expect(counts.byCategory, {'work': 2, 'home': 2});
      expect(counts.noCategory, 1);
    });

    test('an unknown status counts as pending', () {
      final counts = searchCounts([
        task('a', status: 'archived'),
        task('b', status: ''),
        task('c', status: 'done'),
      ], live);

      expect(counts.pending, 2);
      expect(counts.done, 1);
    });

    test('a null or deleted category counts under no category', () {
      final counts = searchCounts([
        task('a'),
        task('b', categoryId: 'deleted'),
        task('c', categoryId: 'work'),
      ], live);

      expect(counts.noCategory, 2);
      expect(counts.byCategory, {'work': 1, 'home': 0});
      expect(counts.byCategory.containsKey('deleted'), isFalse);
    });

    test('the statuses, and the categories, each add up to all', () {
      final counts = searchCounts([
        task('a', categoryId: 'work', status: 'ongoing'),
        task('b', categoryId: 'gone', status: 'paused'),
        task('c', status: 'done'),
        task('d', categoryId: 'home'),
        task('e', categoryId: 'home', status: 'done'),
        task('f', categoryId: 'work'),
        task('g'),
      ], live);

      expect(counts.all, 7);
      expect(counts.pending + counts.ongoing + counts.done, counts.all);
      expect(
        counts.byCategory.values.fold<int>(0, (sum, n) => sum + n) +
            counts.noCategory,
        counts.all,
      );
    });
  });

  group('events', () {
    /// A timed event of one hour unless [endAt] is given.
    Task event(
      String id, {
      String? title,
      String? categoryId,
      required DateTime startAt,
      DateTime? endAt,
      bool allDay = false,
      DateTime? createdAt,
    }) {
      final created = createdAt ?? day(-30);
      return Task(
        id: id,
        userId: 'user',
        title: title ?? id,
        status: 'pending',
        priority: 'medium',
        kind: 'event',
        categoryId: categoryId,
        dueAt: startAt,
        endAt: endAt ??
            (allDay ? startAt : startAt.add(const Duration(hours: 1))),
        eventAllDay: allDay,
        isRecurring: false,
        createdAt: created,
        updatedAt: created,
      );
    }

    final mixed = [
      event('e1', title: 'Review', categoryId: 'work', startAt: day(1, 9)),
      event('e2', title: 'Review', startAt: day(3, 9)),
      task('a', title: 'Review', categoryId: 'work', dueAt: day(2)),
      task('b', title: 'Review', status: 'done', dueAt: day(4)),
    ];

    test('have a count of their own and are in no other', () {
      final counts = searchCounts(mixed, live);

      expect(counts.events, 2);
      expect(
        [counts.pending, counts.ongoing, counts.done, counts.all],
        [1, 0, 1, 2],
      );
      expect(counts.byCategory, {'work': 1, 'home': 0});
      expect(counts.noCategory, 1);
      expect(searchCounts([task('a')], live).events, 0);
    });

    test('are in no task tile', () {
      for (final (scope, found) in const [
        (AllTasksScope(), ['a', 'b']),
        (StatusScope('pending'), ['a']),
        (StatusScope('done'), ['b']),
        (CategoryScope('work'), ['a']),
        (NoCategoryScope(), ['b']),
      ]) {
        for (final query in ['', 'review']) {
          expect(
            search(mixed, SearchCriteria(scope: scope, query: query)),
            found,
            reason: '$scope "$query"',
          );
        }
      }
    });

    test('the Events tile lists coming ones first, then ended ones', () {
      final events = [
        event('ended long ago', startAt: day(-9, 9)),
        event('ended today', startAt: day(0, 9)),
        // Over at the midnight after its last day, so after 'yesterday noon'.
        event('all day yesterday', startAt: day(-1), allDay: true),
        event('yesterday noon', startAt: day(-1, 12)),
        event('next week', startAt: day(7, 9)),
        event('running', startAt: day(0, 14)),
        event('several days',
            startAt: day(-2), endAt: day(1), allDay: true),
        event('all day today', startAt: day(0), allDay: true),
        task('a', dueAt: day(0, 10)),
      ];

      expect(search(events, const SearchCriteria(scope: EventsScope())), [
        'several days',
        'all day today',
        'running',
        'next week',
        'ended today',
        'all day yesterday',
        'yesterday noon',
        'ended long ago',
      ]);
    });

    test('the Events tile takes the query, the category and the sorts', () {
      final events = [
        event('1',
            title: 'Lunch', startAt: day(-1, 9), createdAt: day(-2)),
        event('2',
            title: 'design', categoryId: 'work', startAt: day(1, 9)),
        event('3',
            title: 'Breakfast', startAt: day(2, 9), createdAt: day(-1)),
      ];
      List<String> found(SearchCriteria criteria) =>
          search(events, criteria.withScope(const EventsScope()));

      expect(found(const SearchCriteria(query: 'LUN')), ['1']);
      expect(found(const SearchCriteria(categoryIds: {'work'})), ['2']);
      expect(
        found(const SearchCriteria(sort: SearchSort.created)),
        ['3', '1', '2'],
      );
      expect(
        found(const SearchCriteria(sort: SearchSort.aToZ)),
        ['3', '2', '1'],
      );
    });

    test('the Events tile opens without what an event has none of', () {
      const asked = SearchCriteria(
        query: 'a',
        statuses: {'done'},
        priorities: {'high'},
        categoryIds: {'work'},
        sort: SearchSort.priority,
      );

      expect(
        asked.withScope(const EventsScope()),
        const SearchCriteria(
          query: 'a',
          scope: EventsScope(),
          categoryIds: {'work'},
        ),
      );
      expect(
        const SearchCriteria(sort: SearchSort.aToZ)
            .withScope(const EventsScope())
            .sort,
        SearchSort.aToZ,
      );
    });

    test('typing finds both, an event by its start where a task is by due', () {
      expect(
        search(mixed, const SearchCriteria(query: 'review')),
        ['e1', 'a', 'e2', 'b'],
      );
      // An ended event keeps its place here.
      expect(
        search([
          task('later', title: 'x', dueAt: day(1)),
          event('ended', title: 'x', startAt: day(-1, 9)),
        ], const SearchCriteria(query: 'x')),
        ['ended', 'later'],
      );
    });

    test('by priority they come after every task, by start', () {
      final both = [
        event('late', startAt: day(5, 9)),
        event('early', startAt: day(1, 9)),
        task('low', priority: 'low', dueAt: day(9)),
        task('undated', priority: 'low', createdAt: day(-40)),
        task('urgent', priority: 'urgent', dueAt: day(9)),
      ];

      expect(
        search(both, const SearchCriteria(sort: SearchSort.priority)),
        ['urgent', 'low', 'undated', 'early', 'late'],
      );
    });

    test('created and A to Z treat both alike', () {
      final both = [
        task('t1', title: 'Banana', createdAt: day(-3)),
        event('e1', title: 'apple', startAt: day(1), createdAt: day(-2)),
        task('t2', title: 'Cherry', createdAt: day(-1)),
      ];

      expect(
        search(both, const SearchCriteria(sort: SearchSort.created)),
        ['t2', 'e1', 't1'],
      );
      expect(
        search(both, const SearchCriteria(sort: SearchSort.aToZ)),
        ['e1', 't1', 't2'],
      );
    });

    test('a status or priority filter leaves them out', () {
      for (final (criteria, found) in const [
        (SearchCriteria(statuses: {'pending'}), ['a']),
        (SearchCriteria(priorities: {'medium'}), ['a', 'b']),
        (SearchCriteria(scope: EventsScope(), statuses: {'pending'}), []),
        (SearchCriteria(scope: EventsScope(), priorities: {'medium'}), []),
      ]) {
        expect(search(mixed, criteria), found, reason: '$criteria');
      }
    });

    test('the category filter applies to both', () {
      expect(
        search(
          mixed,
          const SearchCriteria(query: 'review', categoryIds: {'work'}),
        ),
        ['e1', 'a'],
      );
      expect(
        search(mixed, const SearchCriteria(categoryIds: {'home'})),
        isEmpty,
      );
    });

    test('the count line says what was found', () {
      final e = event('e', startAt: day(1));
      final t = task('t');

      expect(searchCountLine([t], null), '1 task');
      expect(searchCountLine([t, t], null), '2 tasks');
      expect(searchCountLine([e], null), '1 event');
      expect(searchCountLine([e, e], null), '2 events');
      expect(searchCountLine([t, e], null), '2 results');
      expect(searchCountLine([], null), '0 results');
      expect(searchCountLine([e], const EventsScope()), '1 event');
      expect(searchCountLine([], const EventsScope()), '0 events');
      expect(searchCountLine([t], const AllTasksScope()), '1 task');
      expect(searchCountLine([], const StatusScope('done')), '0 tasks');
    });

    test('the filter button says what the list will show', () {
      final items = [
        task('a', title: 'Review notes', categoryId: 'work'),
        task('b', title: 'Review budget', status: 'done'),
        event('e', title: 'Review call', startAt: day(1)),
        event('f', title: 'Trip', startAt: day(2)),
      ];
      String show(SearchCriteria criteria) {
        final label = searchShowLabel(items, criteria, live, now: now);
        // The same rows and words as the list and its count line.
        final found = searchResults(items, criteria, live, now: now);
        expect(label, 'Show ${searchCountLine(found, criteria.scope)}');
        return label;
      }

      // Tasks and events, only events, and only tasks.
      expect(show(const SearchCriteria(query: 'review')), 'Show 3 results');
      expect(show(const SearchCriteria(query: 'trip')), 'Show 1 event');
      expect(show(const SearchCriteria(query: 'budget')), 'Show 1 task');

      // A status or priority filter leaves events out.
      expect(
        show(const SearchCriteria(query: 'review', statuses: {'pending'})),
        'Show 1 task',
      );
      expect(
        show(const SearchCriteria(
          query: 'review',
          statuses: {'pending', 'done'},
        )),
        'Show 2 tasks',
      );
      expect(
        show(const SearchCriteria(query: 'review', priorities: {'medium'})),
        'Show 2 tasks',
      );
      expect(
        show(const SearchCriteria(query: 'trip', statuses: {'pending'})),
        'Show 0 results',
      );

      // An open tile keeps its own word.
      expect(show(const SearchCriteria(scope: AllTasksScope())), 'Show 2 tasks');
      expect(
        show(const SearchCriteria(scope: CategoryScope('work'))),
        'Show 1 task',
      );
      expect(
        show(const SearchCriteria(scope: StatusScope('ongoing'))),
        'Show 0 tasks',
      );
      expect(show(const SearchCriteria(scope: EventsScope())), 'Show 2 events');
    });

    test('a row says when they are', () {
      String when(Task e) => searchEventWhen(eventFirstEntry(e, now), now);

      expect(when(event('e', startAt: day(0, 13))), 'Today, 13:00 \u2013 14:00');
      expect(when(event('e', startAt: day(0), allDay: true)), 'Today, all day');
      expect(
        when(event('e', startAt: day(6, 13), endAt: day(6, 15))),
        'Sun 21 Jun, 13:00 \u2013 15:00',
      );
      expect(
        when(event('e', startAt: day(6), allDay: true)),
        'Sun 21 Jun, all day',
      );
      expect(
        when(event('e', startAt: day(3), endAt: day(4), allDay: true)),
        'Thu 18 Jun \u2013 Fri 19 Jun',
      );
      expect(
        when(event('e', startAt: day(3, 22), endAt: day(4, 23))),
        'Thu 18 Jun, 22:00 \u2013 Fri 19 Jun, 23:00',
      );
      // Up to midnight is still one day.
      expect(
        when(event('e', startAt: day(3, 22), endAt: day(4))),
        'Thu 18 Jun, 22:00 \u2013 00:00',
      );
    });
  });

  group('searchResults filters', () {
    final tasks = [
      task('a',
          title: 'Reply to landlord',
          categoryId: 'home',
          priority: 'urgent',
          dueAt: day(1)),
      task('b',
          title: 'Prepare proposal',
          categoryId: 'work',
          status: 'ongoing',
          priority: 'high',
          dueAt: day(2)),
      task('c',
          title: 'Weekly REVIEW',
          categoryId: 'work',
          status: 'done',
          priority: 'low',
          dueAt: day(3)),
      task('d', title: 'Buy milk', dueAt: day(4)),
      task('e',
          title: 'Old task',
          categoryId: 'deleted',
          status: 'archived',
          priority: 'whenever',
          dueAt: day(5)),
    ];

    test('no criteria keeps every task', () {
      expect(search(tasks, const SearchCriteria()), ['a', 'b', 'c', 'd', 'e']);
    });

    test('the query matches part of the title, ignoring case', () {
      expect(
        search(tasks, const SearchCriteria(query: 're')),
        ['a', 'b', 'c'],
      );
      expect(search(tasks, const SearchCriteria(query: 'REVIEW')), ['c']);
      expect(search(tasks, const SearchCriteria(query: 'zebra')), isEmpty);
    });

    test('the query is trimmed, and a blank one keeps every task', () {
      expect(search(tasks, const SearchCriteria(query: '  milk ')), ['d']);
      expect(
        search(tasks, const SearchCriteria(query: '   ')),
        ['a', 'b', 'c', 'd', 'e'],
      );
    });

    test('the status filter keeps the chosen statuses', () {
      expect(
        search(tasks, const SearchCriteria(statuses: {'ongoing'})),
        ['b'],
      );
      expect(
        search(tasks, const SearchCriteria(statuses: {'ongoing', 'done'})),
        ['b', 'c'],
      );
    });

    test('an unknown status is filtered as pending', () {
      expect(
        search(tasks, const SearchCriteria(statuses: {'pending'})),
        ['a', 'd', 'e'],
      );
    });

    test('the priority filter keeps the chosen priorities', () {
      expect(
        search(tasks, const SearchCriteria(priorities: {'urgent'})),
        ['a'],
      );
      expect(
        search(tasks, const SearchCriteria(priorities: {'urgent', 'high'})),
        ['a', 'b'],
      );
    });

    test('an unknown priority is filtered as medium', () {
      expect(
        search(tasks, const SearchCriteria(priorities: {'medium'})),
        ['d', 'e'],
      );
    });

    test('the category filter keeps the chosen categories', () {
      expect(
        search(tasks, const SearchCriteria(categoryIds: {'work'})),
        ['b', 'c'],
      );
      expect(
        search(tasks, const SearchCriteria(categoryIds: {'work', 'home'})),
        ['a', 'b', 'c'],
      );
    });

    test('the category filter does not find a deleted category', () {
      expect(
        search(tasks, const SearchCriteria(categoryIds: {'deleted'})),
        isEmpty,
      );
    });

    test('a task must pass the query and every filter together', () {
      expect(
        search(
          tasks,
          const SearchCriteria(query: 're', categoryIds: {'work'}),
        ),
        ['b', 'c'],
      );
      expect(
        search(
          tasks,
          const SearchCriteria(
            query: 're',
            categoryIds: {'work'},
            statuses: {'done'},
          ),
        ),
        ['c'],
      );
      expect(
        search(
          tasks,
          const SearchCriteria(
            query: 're',
            categoryIds: {'work'},
            statuses: {'done'},
            priorities: {'urgent'},
          ),
        ),
        isEmpty,
      );
    });

    test('the all tasks scope keeps every task', () {
      expect(
        search(tasks, const SearchCriteria(scope: AllTasksScope())),
        ['a', 'b', 'c', 'd', 'e'],
      );
    });

    test('a status scope keeps that status', () {
      expect(
        search(tasks, const SearchCriteria(scope: StatusScope('done'))),
        ['c'],
      );
      expect(
        search(tasks, const SearchCriteria(scope: StatusScope('pending'))),
        ['a', 'd', 'e'],
      );
    });

    test('a category scope keeps that category', () {
      expect(
        search(tasks, const SearchCriteria(scope: CategoryScope('work'))),
        ['b', 'c'],
      );
    });

    test('the no category scope keeps null and deleted categories', () {
      expect(
        search(tasks, const SearchCriteria(scope: NoCategoryScope())),
        ['d', 'e'],
      );
    });

    test('the scope is narrowed by the query and the filters', () {
      expect(
        search(
          tasks,
          const SearchCriteria(scope: CategoryScope('work'), query: 'week'),
        ),
        ['c'],
      );
      expect(
        search(
          tasks,
          const SearchCriteria(
            scope: CategoryScope('work'),
            statuses: {'ongoing'},
          ),
        ),
        ['b'],
      );
      expect(
        search(
          tasks,
          const SearchCriteria(
            scope: StatusScope('done'),
            categoryIds: {'home'},
          ),
        ),
        isEmpty,
      );
    });

    test('the list given is left as it was', () {
      final given = [...tasks.reversed];
      searchResults(given, const SearchCriteria(), live, now: now);

      expect(ids(given), ['e', 'd', 'c', 'b', 'a']);
    });
  });

  group('searchResults sort', () {
    test('by due date: earliest first, undated last', () {
      final tasks = [
        task('undated'),
        task('late', dueAt: day(5)),
        task('early', dueAt: day(-2)),
        task('middle', dueAt: day(1, 9)),
      ];

      expect(
        search(tasks, const SearchCriteria()),
        ['early', 'middle', 'late', 'undated'],
      );
    });

    test('by priority: urgent, high, medium, low', () {
      final tasks = [
        task('low', priority: 'low'),
        task('medium', priority: 'medium'),
        task('urgent', priority: 'urgent'),
        task('high', priority: 'high'),
      ];

      expect(
        search(tasks, const SearchCriteria(sort: SearchSort.priority)),
        ['urgent', 'high', 'medium', 'low'],
      );
    });

    test('by created: newest first', () {
      final tasks = [
        task('old', createdAt: day(-9)),
        task('new', createdAt: day(-1)),
        task('middle', createdAt: day(-4)),
      ];

      expect(
        search(tasks, const SearchCriteria(sort: SearchSort.created)),
        ['new', 'middle', 'old'],
      );
    });

    test('A to Z: by title, ignoring case', () {
      final tasks = [
        task('1', title: 'banana'),
        task('2', title: 'Cherry'),
        task('3', title: 'apple'),
        task('4', title: 'Apricot'),
      ];

      expect(
        search(tasks, const SearchCriteria(sort: SearchSort.aToZ)),
        ['3', '4', '1', '2'],
      );
    });

    test('ties go to the task created last, in every sort', () {
      final tasks = [
        task('old',
            title: 'Same', dueAt: day(1), createdAt: day(-9)),
        task('new',
            title: 'same', dueAt: day(1), createdAt: day(-1)),
        task('middle',
            title: 'SAME', dueAt: day(1), createdAt: day(-4)),
      ];

      for (final sort in SearchSort.values) {
        expect(
          search(tasks, SearchCriteria(sort: sort)),
          ['new', 'middle', 'old'],
          reason: '$sort',
        );
      }
    });

    test('undated tasks are ordered among themselves by newest created', () {
      final tasks = [
        task('old', createdAt: day(-9)),
        task('dated', dueAt: day(3), createdAt: day(-20)),
        task('new', createdAt: day(-1)),
      ];

      expect(search(tasks, const SearchCriteria()), ['dated', 'new', 'old']);
    });
  });

  group('SearchCriteria', () {
    test('starts with nothing asked for', () {
      const criteria = SearchCriteria();

      expect(criteria.query, '');
      expect(criteria.scope, isNull);
      expect(criteria.statuses, isEmpty);
      expect(criteria.priorities, isEmpty);
      expect(criteria.categoryIds, isEmpty);
      expect(criteria.sort, SearchSort.dueDate);
      expect(criteria.isBrowsing, isTrue);
      expect(criteria.filterCount, 0);
    });

    test('a toggle adds a value, and a second one takes it out', () {
      const start = SearchCriteria();

      final status = start.toggleStatus('done');
      expect(status.statuses, {'done'});
      expect(status.toggleStatus('ongoing').statuses, {'done', 'ongoing'});
      expect(status.toggleStatus('done').statuses, isEmpty);

      final priority = start.togglePriority('high');
      expect(priority.priorities, {'high'});
      expect(priority.togglePriority('high').priorities, isEmpty);

      final category = start.toggleCategory('work');
      expect(category.categoryIds, {'work'});
      expect(category.toggleCategory('work').categoryIds, isEmpty);
    });

    test('a toggle leaves the criteria it was called on as they were', () {
      const start = SearchCriteria();
      start.toggleStatus('done');

      expect(start.statuses, isEmpty);
    });

    test('a toggle changes its own filter only', () {
      final criteria = const SearchCriteria(query: 're')
          .withScope(const StatusScope('done'))
          .toggleStatus('done')
          .togglePriority('high');

      expect(criteria.query, 're');
      expect(criteria.scope, const StatusScope('done'));
      expect(criteria.statuses, {'done'});
      expect(criteria.priorities, {'high'});
      expect(criteria.categoryIds, isEmpty);
    });

    test('clearFilters empties the filters and resets the sort only', () {
      final criteria = const SearchCriteria(query: 're')
          .withScope(const CategoryScope('work'))
          .toggleStatus('done')
          .togglePriority('high')
          .toggleCategory('home')
          .withSort(SearchSort.aToZ)
          .clearFilters();

      expect(criteria.statuses, isEmpty);
      expect(criteria.priorities, isEmpty);
      expect(criteria.categoryIds, isEmpty);
      expect(criteria.sort, SearchSort.dueDate);
      expect(criteria.query, 're');
      expect(criteria.scope, const CategoryScope('work'));
    });

    test('withScope sets the scope, and null clears it', () {
      final scoped =
          const SearchCriteria().withScope(const CategoryScope('work'));
      expect(scoped.scope, const CategoryScope('work'));

      expect(scoped.withScope(null).scope, isNull);
    });

    test('the scope is kept by the other changes', () {
      final scoped =
          const SearchCriteria().withScope(const NoCategoryScope());

      expect(scoped.withQuery('a').scope, const NoCategoryScope());
      expect(scoped.withSort(SearchSort.created).scope,
          const NoCategoryScope());
      expect(scoped.toggleStatus('done').scope, const NoCategoryScope());
    });

    test('trimmedQuery drops the spaces around the query', () {
      expect(const SearchCriteria(query: '  re ').trimmedQuery, 're');
      expect(const SearchCriteria(query: '   ').trimmedQuery, '');
    });

    test('isBrowsing ends with a query, a scope or a filter', () {
      const start = SearchCriteria();

      expect(start.withQuery('   ').isBrowsing, isTrue);
      expect(start.withQuery('a').isBrowsing, isFalse);
      expect(start.withScope(const AllTasksScope()).isBrowsing, isFalse);
      expect(start.toggleStatus('done').isBrowsing, isFalse);
      expect(start.togglePriority('low').isBrowsing, isFalse);
      expect(start.toggleCategory('work').isBrowsing, isFalse);
    });

    test('isBrowsing is not ended by the sort alone', () {
      expect(
        const SearchCriteria().withSort(SearchSort.aToZ).isBrowsing,
        isTrue,
      );
    });

    test('filterCount counts the filters in use and a changed sort', () {
      const start = SearchCriteria();

      expect(start.toggleStatus('done').filterCount, 1);
      expect(
        start.toggleStatus('done').toggleStatus('ongoing').filterCount,
        1,
      );
      expect(
        start.toggleStatus('done').togglePriority('high').filterCount,
        2,
      );
      expect(
        start
            .toggleStatus('done')
            .togglePriority('high')
            .toggleCategory('work')
            .withSort(SearchSort.priority)
            .filterCount,
        4,
      );
      expect(start.withSort(SearchSort.created).filterCount, 1);
      expect(start.withSort(SearchSort.dueDate).filterCount, 0);
    });

    test('filterCount leaves the query and the scope out', () {
      expect(
        const SearchCriteria(query: 're')
            .withScope(const AllTasksScope())
            .filterCount,
        0,
      );
    });

    test('two criteria that ask for the same are equal', () {
      final a = const SearchCriteria(query: 're')
          .withScope(const StatusScope('done'))
          .toggleStatus('done')
          .toggleStatus('ongoing');
      final b = const SearchCriteria(query: 're')
          .withScope(const StatusScope('done'))
          .toggleStatus('ongoing')
          .toggleStatus('done');

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == b.withQuery('r'), isFalse);
      expect(a == b.withScope(null), isFalse);
      expect(a == b.toggleStatus('done'), isFalse);
      expect(a == b.withSort(SearchSort.aToZ), isFalse);
    });
  });

  group('SearchScope', () {
    test('scopes of one kind with one value are equal', () {
      expect(const AllTasksScope(), const AllTasksScope());
      expect(const NoCategoryScope(), const NoCategoryScope());
      expect(const StatusScope('done'), const StatusScope('done'));
      expect(const CategoryScope('work'), const CategoryScope('work'));
      expect(const StatusScope('done').hashCode,
          const StatusScope('done').hashCode);
    });

    test('scopes of another kind or value are not', () {
      const SearchScope all = AllTasksScope();
      const SearchScope none = NoCategoryScope();
      const SearchScope status = StatusScope('x');
      const SearchScope category = CategoryScope('x');

      expect(all == none, isFalse);
      expect(status == category, isFalse);
      expect(status == const StatusScope('y'), isFalse);
      expect(category == const CategoryScope('y'), isFalse);
    });
  });

  group('titleMatchRanges', () {
    test('finds the query whatever its case or the title\'s', () {
      expect(
        titleMatchRanges('Reply to landlord', 're'),
        [(start: 0, end: 2)],
      );
      expect(
        titleMatchRanges('Prepare client proposal', 'RE'),
        [(start: 1, end: 3)],
      );
    });

    test('finds every place, left to right', () {
      expect(
        titleMatchRanges('Review the Weekly REVIEW', 'review'),
        [(start: 0, end: 6), (start: 18, end: 24)],
      );
    });

    test('places do not overlap', () {
      expect(
        titleMatchRanges('aaaa', 'aa'),
        [(start: 0, end: 2), (start: 2, end: 4)],
      );
      expect(titleMatchRanges('aaa', 'aa'), [(start: 0, end: 2)]);
    });

    test('the query is trimmed', () {
      expect(
        titleMatchRanges('Buy milk', '  milk '),
        [(start: 4, end: 8)],
      );
    });

    test('an empty or blank query finds nothing', () {
      expect(titleMatchRanges('Buy milk', ''), isEmpty);
      expect(titleMatchRanges('Buy milk', '   '), isEmpty);
    });

    test('a query that is not there finds nothing', () {
      expect(titleMatchRanges('Buy milk', 'zebra'), isEmpty);
      expect(titleMatchRanges('', 'a'), isEmpty);
    });

    test('a query with pattern characters is read as plain text', () {
      expect(
        titleMatchRanges('Pay 50% (a.b)', '(a.b)'),
        [(start: 8, end: 13)],
      );
      expect(titleMatchRanges('Pay 50% (axb)', 'a.b'), isEmpty);
    });
  });
}
