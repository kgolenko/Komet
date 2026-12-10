import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/media/rlottie/rlottie_memory_budget.dart';

void main() {
  test('evicts released clips before charging capacity for another clip', () {
    final budget = RlottieMemoryBudget(readyLimit: 100, workLimit: 16);
    final evicted = <String>[];
    expect(budget.reserveFrames('old', 40, () => evicted.add('old')), isTrue);
    budget.setActive('old', false);
    expect(
      budget.reserveFrames('active', 40, () => evicted.add('active')),
      isTrue,
    );
    expect(budget.reserveFrames('new', 50, () => evicted.add('new')), isTrue);
    expect(evicted, ['old']);
    expect(budget.readyBytes, 90);
    expect(budget.reserveFrames('overflow', 20, () {}), isFalse);
    expect(budget.readyBytes, 90);
  });

  test('rejects a third worker and work beyond the byte budget', () {
    final budget = RlottieMemoryBudget(readyLimit: 100, workLimit: 16);
    expect(budget.reserveWork(9), isTrue);
    expect(budget.reserveWork(8), isFalse);
    expect(budget.reserveWork(6), isTrue);
    expect(budget.reserveWork(1), isFalse);
    budget.releaseWork(9);
    expect(budget.reserveWork(8), isTrue);
  });
}
