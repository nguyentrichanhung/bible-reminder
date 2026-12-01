import '../domain/goal.dart';

abstract interface class GoalStore {
  Future<Goal?> load();
  Future<void> save(Goal goal);
}

class InMemoryGoalStore implements GoalStore {
  InMemoryGoalStore({Goal? initialGoal}) : _goal = initialGoal;

  Goal? _goal;

  @override
  Future<Goal?> load() async => _goal;

  @override
  Future<void> save(Goal goal) async => _goal = goal;
}
