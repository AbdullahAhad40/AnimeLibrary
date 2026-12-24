import 'package:anime_library/features/player/player_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_player_engine.dart';

class _ThrowingDisposeEngine extends FakePlayerEngine {
  @override
  Future<void> dispose() async {
    disposeCalls++;
    throw StateError('disposal failed');
  }
}

void main() {
  test('acquire disposes the previous engine and keeps one active', () async {
    final engines = <FakePlayerEngine>[FakePlayerEngine(), FakePlayerEngine()];
    var next = 0;
    final owner = PlayerEngineOwner(() => engines[next++]);

    final first = owner.acquire();
    expect(identical(first, engines[0]), isTrue);
    expect(identical(owner.active, first), isTrue);

    final second = owner.acquire();
    expect(identical(second, engines[1]), isTrue);
    expect(identical(owner.active, second), isTrue);
    expect(engines[0].disposeCalls, 1);
    expect(engines[1].disposeCalls, 0);

    // A stale release of the replaced engine must not dispose the new one.
    await owner.release(first);
    expect(engines[0].disposeCalls, 1);
    expect(engines[1].disposeCalls, 0);
    expect(identical(owner.active, second), isTrue);

    await owner.release(second);
    expect(engines[1].disposeCalls, 1);
    expect(owner.active, isNull);

    // Releasing again is a safe no-op.
    await owner.release(second);
    expect(engines[1].disposeCalls, 1);
  });

  test('disposeAll releases the active engine exactly once', () async {
    final engine = FakePlayerEngine();
    final owner = PlayerEngineOwner(() => engine);

    final active = owner.acquire();
    expect(identical(active, engine), isTrue);
    await owner.disposeAll();
    expect(engine.disposeCalls, 1);
    expect(owner.active, isNull);

    await owner.disposeAll();
    expect(engine.disposeCalls, 1);
  });

  test('a failed engine creation leaves no active engine', () async {
    final previous = FakePlayerEngine();
    var calls = 0;
    final owner = PlayerEngineOwner(() {
      calls++;
      if (calls == 1) {
        return previous;
      }
      throw StateError('native initialization failed');
    });

    final active = owner.acquire();
    expect(identical(active, previous), isTrue);
    expect(() => owner.acquire(), throwsStateError);
    expect(owner.active, isNull);
    expect(previous.disposeCalls, 1);
  });

  test('disposal errors are swallowed', () async {
    final owner = PlayerEngineOwner(_ThrowingDisposeEngine.new);
    final engine = owner.acquire();

    await expectLater(owner.release(engine), completes);
    expect(owner.active, isNull);
  });
}
