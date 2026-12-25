import 'package:anime_library/shared/selection/anime_selection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  test('initial state is inactive and empty', () {
    final state = container.read(homeSelectionProvider);
    expect(state.selectionMode, isFalse);
    expect(state.selectedIds, isEmpty);
    expect(state.isEmpty, isTrue);
    expect(state.count, 0);
  });

  test('enterSelection activates with zero selected', () {
    container.read(homeSelectionProvider.notifier).enterSelection();
    final state = container.read(homeSelectionProvider);
    expect(state.selectionMode, isTrue);
    expect(state.selectedIds, isEmpty);
    expect(state.count, 0);
  });

  test('startSelectionWith selects only that ID', () {
    final notifier = container.read(librarySelectionProvider.notifier);
    notifier.startSelectionWith(4);
    expect(container.read(librarySelectionProvider).selectionMode, isTrue);
    expect(container.read(librarySelectionProvider).selectedIds, {4});
  });

  test('toggle adds and removes while active', () {
    final notifier = container.read(homeSelectionProvider.notifier);
    notifier.enterSelection();
    notifier.toggleSelected(1);
    notifier.toggleSelected(2);
    expect(container.read(homeSelectionProvider).selectedIds, {1, 2});

    notifier.toggleSelected(1);
    expect(container.read(homeSelectionProvider).selectedIds, {2});
  });

  test('toggle is ignored while inactive', () {
    container.read(homeSelectionProvider.notifier).toggleSelected(1);
    final state = container.read(homeSelectionProvider);
    expect(state.selectionMode, isFalse);
    expect(state.selectedIds, isEmpty);
  });

  test('clearSelection keeps selection mode active', () {
    final notifier = container.read(homeSelectionProvider.notifier);
    notifier.startSelectionWith(3);
    notifier.clearSelection();
    final state = container.read(homeSelectionProvider);
    expect(state.selectionMode, isTrue);
    expect(state.selectedIds, isEmpty);
  });

  test('exitSelection clears and deactivates; repeat is a safe no-op', () {
    final notifier = container.read(homeSelectionProvider.notifier);
    notifier.startSelectionWith(3);
    notifier.exitSelection();
    var state = container.read(homeSelectionProvider);
    expect(state.selectionMode, isFalse);
    expect(state.selectedIds, isEmpty);

    var notifications = 0;
    container.listen(homeSelectionProvider, (previous, next) {
      notifications++;
    });
    notifier.exitSelection();
    state = container.read(homeSelectionProvider);
    expect(notifications, 0);
    expect(state.selectionMode, isFalse);
  });

  test('selectAll replaces selection with visible IDs only', () {
    final notifier = container.read(librarySelectionProvider.notifier);
    notifier.startSelectionWith(9);
    notifier.selectAll([1, 2, 3]);
    final state = container.read(librarySelectionProvider);
    expect(state.selectionMode, isTrue);
    expect(state.selectedIds, {1, 2, 3});
  });

  test('retainVisible intersects and only notifies when changed', () {
    final notifier = container.read(librarySelectionProvider.notifier);
    notifier.enterSelection();
    notifier.toggleSelected(1);
    notifier.toggleSelected(2);
    notifier.toggleSelected(3);

    var notifications = 0;
    container.listen(librarySelectionProvider, (previous, next) {
      notifications++;
    });

    notifier.retainVisible([1, 2, 3, 4]);
    expect(notifications, 0);
    expect(container.read(librarySelectionProvider).selectedIds, {1, 2, 3});

    notifier.retainVisible([2, 4]);
    expect(notifications, 1);
    expect(container.read(librarySelectionProvider).selectedIds, {2});

    notifier.retainVisible(const <int>[]);
    expect(notifications, 2);
    final state = container.read(librarySelectionProvider);
    expect(state.selectionMode, isTrue);
    expect(state.selectedIds, isEmpty);
  });

  test('retainVisible is ignored while inactive', () {
    final notifier = container.read(librarySelectionProvider.notifier);
    notifier.retainVisible(const <int>[]);
    final state = container.read(librarySelectionProvider);
    expect(state.selectionMode, isFalse);
    expect(state.selectedIds, isEmpty);
  });

  test('Home and Library providers are independent instances', () {
    container.read(homeSelectionProvider.notifier).startSelectionWith(1);
    container.read(librarySelectionProvider.notifier).startSelectionWith(2);

    expect(container.read(homeSelectionProvider).selectedIds, {1});
    expect(container.read(librarySelectionProvider).selectedIds, {2});

    container.read(homeSelectionProvider.notifier).exitSelection();
    expect(container.read(homeSelectionProvider).selectionMode, isFalse);
    expect(container.read(librarySelectionProvider).selectionMode, isTrue);
    expect(container.read(librarySelectionProvider).selectedIds, {2});
  });
}
