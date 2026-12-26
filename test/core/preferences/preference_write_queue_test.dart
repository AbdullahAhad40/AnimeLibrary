import 'dart:async';

import 'package:anime_library/core/preferences/preference_write_queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('serializes writes in submission order', () async {
    final queue = PreferenceWriteQueue<String>(initialValue: 'initial');
    final log = <String>[];
    final gate = Completer<void>();

    final first = queue.submit(
      value: 'first',
      persist: (value) async {
        log.add('start:$value');
        await gate.future;
        log.add('end:$value');
      },
      onRevert: (_) => fail('first write should not revert'),
    );
    final second = queue.submit(
      value: 'second',
      persist: (value) async {
        log.add('start:$value');
        log.add('end:$value');
      },
      onRevert: (_) => fail('second write should not revert'),
    );

    await pumpEventQueue();
    expect(log, ['start:first']);
    expect(queue.latestVersion, 2);

    gate.complete();
    await Future.wait([first, second]);
    expect(log, [
      'start:first',
      'end:first',
      'start:second',
      'end:second',
    ]);
    expect(queue.confirmedValue, 'second');
  });

  test('stale failed write is ignored and cannot revert a newer selection', () async {
    final queue = PreferenceWriteQueue<String>(initialValue: 'initial');
    final reverted = <String>[];
    final gate = Completer<void>();

    final first = queue.submit(
      value: 'first',
      persist: (_) async {
        await gate.future;
        throw StateError('first failed');
      },
      onRevert: reverted.add,
    );
    final second = queue.submit(
      value: 'second',
      persist: (_) async {},
      onRevert: reverted.add,
    );

    gate.complete();
    await first;
    await second;

    expect(reverted, isEmpty);
    expect(queue.confirmedValue, 'second');
  });

  test('latest failure reverts to the last confirmed value and rethrows', () async {
    final queue = PreferenceWriteQueue<String>(initialValue: 'initial');
    final reverted = <String>[];

    await expectLater(
      queue.submit(
        value: 'bad',
        persist: (_) async => throw StateError('write failed'),
        onRevert: reverted.add,
      ),
      throwsStateError,
    );

    expect(reverted, ['initial']);
    expect(queue.confirmedValue, 'initial');
  });

  test('latest failure after an earlier success reverts to the earlier confirmation', () async {
    final queue = PreferenceWriteQueue<String>(initialValue: 'initial');
    final reverted = <String>[];

    await queue.submit(
      value: 'good',
      persist: (_) async {},
      onRevert: (_) => fail('successful write should not revert'),
    );
    expect(queue.confirmedValue, 'good');

    await expectLater(
      queue.submit(
        value: 'bad',
        persist: (_) async => throw StateError('write failed'),
        onRevert: reverted.add,
      ),
      throwsStateError,
    );

    expect(reverted, ['good']);
    expect(queue.confirmedValue, 'good');
  });

  test('stale failure followed by latest failure reverts only once to confirmed', () async {
    final queue = PreferenceWriteQueue<String>(initialValue: 'initial');
    final reverted = <String>[];
    final gate = Completer<void>();

    final first = queue.submit(
      value: 'stale',
      persist: (_) async {
        await gate.future;
        throw StateError('stale failed');
      },
      onRevert: reverted.add,
    );
    final second = queue.submit(
      value: 'latest',
      persist: (_) async => throw StateError('latest failed'),
      onRevert: reverted.add,
    );

    gate.complete();
    await first;
    await expectLater(second, throwsStateError);

    expect(reverted, ['initial']);
    expect(queue.confirmedValue, 'initial');
  });

  test('seedConfirmed applies only before the first completed write', () async {
    final queue = PreferenceWriteQueue<String>(initialValue: 'initial');

    queue.seedConfirmed('bootstrap');
    expect(queue.confirmedValue, 'bootstrap');

    await queue.submit(
      value: 'saved',
      persist: (_) async {},
      onRevert: (_) => fail('successful write should not revert'),
    );
    expect(queue.confirmedValue, 'saved');

    queue.seedConfirmed('late-bootstrap');
    expect(queue.confirmedValue, 'saved');
  });

  test('latest failure after bootstrap seeding reverts to the seeded value', () async {
    final queue = PreferenceWriteQueue<String>(initialValue: 'initial');
    queue.seedConfirmed('bootstrap');
    final reverted = <String>[];

    await expectLater(
      queue.submit(
        value: 'bad',
        persist: (_) async => throw StateError('write failed'),
        onRevert: reverted.add,
      ),
      throwsStateError,
    );

    expect(reverted, ['bootstrap']);
    expect(queue.confirmedValue, 'bootstrap');
  });

  test('separate queues serialize and fail independently', () async {
    final firstQueue = PreferenceWriteQueue<String>(initialValue: 'a');
    final secondQueue = PreferenceWriteQueue<String>(initialValue: 'b');
    final gate = Completer<void>();
    final firstReverted = <String>[];
    final secondReverted = <String>[];

    final slow = firstQueue.submit(
      value: 'a2',
      persist: (_) async {
        await gate.future;
        throw StateError('first key failed');
      },
      onRevert: firstReverted.add,
    );

    // The second queue completes and fails while the first is still pending.
    await secondQueue.submit(
      value: 'b2',
      persist: (_) async {},
      onRevert: (_) => fail('successful write should not revert'),
    );
    expect(secondQueue.confirmedValue, 'b2');

    await expectLater(
      secondQueue.submit(
        value: 'b3',
        persist: (_) async => throw StateError('second key failed'),
        onRevert: secondReverted.add,
      ),
      throwsStateError,
    );
    expect(secondReverted, ['b2']);
    expect(firstQueue.latestVersion, 1);

    gate.complete();
    await expectLater(slow, throwsStateError);
    expect(firstReverted, ['a']);
    expect(firstQueue.confirmedValue, 'a');
  });
}
