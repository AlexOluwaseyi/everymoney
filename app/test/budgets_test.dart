import 'package:drift/native.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/repositories/budget_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late BudgetRepository budgets;
  late String food, rent, fun;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    budgets = BudgetRepository(db);
    Future<String> cat(String n) async =>
        (await (db.select(db.categories)..where((c) => c.name.equals(n))).getSingle()).id;
    food = await cat('Food & groceries');
    rent = await cat('Rent & housing');
    fun = await cat('Entertainment');
  });
  tearDown(() => db.close());

  Future<Map<String, int>> limits(String key) async =>
      {for (final b in await budgets.watchFor(key).first) b.categoryId: b.limitAmount};

  test('setting a limit twice updates it instead of adding another', () async {
    await budgets.setLimit(categoryId: food, periodKey: 'cycle:a', limit: 12000000);
    await budgets.setLimit(categoryId: food, periodKey: 'cycle:a', limit: 10000000);
    expect(await limits('cycle:a'), {food: 10000000});
  });

  test('limits belong to one period', () async {
    await budgets.setLimit(categoryId: food, periodKey: 'cycle:a', limit: 100);
    expect(await limits('cycle:b'), isEmpty);
  });

  test('copy brings over missing limits and keeps ones already set', () async {
    await budgets.setLimit(categoryId: food, periodKey: 'cycle:a', limit: 100);
    await budgets.setLimit(categoryId: rent, periodKey: 'cycle:a', limit: 200);
    await budgets.setLimit(categoryId: food, periodKey: 'cycle:b', limit: 999);
    expect(await budgets.copy(from: 'cycle:a', to: 'cycle:b'), 1);
    expect(await limits('cycle:b'), {food: 999, rent: 200});
  });

  test('removed limits disappear and can be set again', () async {
    await budgets.setLimit(categoryId: fun, periodKey: 'cycle:a', limit: 100);
    final b = (await budgets.watchFor('cycle:a').first).single;
    await budgets.remove(b.id);
    expect(await limits('cycle:a'), isEmpty);
    await budgets.setLimit(categoryId: fun, periodKey: 'cycle:a', limit: 50);
    expect(await limits('cycle:a'), {fun: 50});
  });

  test('negative limits are refused', () async {
    expect(() => budgets.setLimit(categoryId: fun, periodKey: 'x', limit: -1), throwsArgumentError);
  });
}
