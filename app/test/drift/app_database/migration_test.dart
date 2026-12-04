// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;
import 'generated/schema_v4.dart' as v4;
import 'generated/schema_v5.dart' as v5;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  // Someone on version 1 with real data upgrades: their account, category,
  // cycle and entry must come through unchanged, and budgets must be usable.
  // (The snapshot classes use raw SQL types: dates are unix seconds, bools 0/1.)
  test('migration from v1 to v2 keeps existing data', () async {
    const t = 1795000000; // a fixed moment, in seconds
    const account = v1.AccountsData(
        id: 'acc', createdAt: t, updatedAt: t, name: 'Access', kind: 'bank', institution: 'Access Bank',
        openingBalance: 1310000, openingAt: t, colorValue: 0xFF7C3AED, archived: 0, sortOrder: 0);
    const category = v1.CategoriesData(
        id: 'food', createdAt: t, updatedAt: t, name: 'Food & groceries', kind: 'expense', iconKey: 'food',
        colorValue: 0xFFDC2626, archived: 0, sortOrder: 0);
    const cycle = v1.CyclesData(id: 'c1', createdAt: t, updatedAt: t, startAt: t);
    const entry = v1.EntriesData(
        id: 'e1', createdAt: t, updatedAt: t, kind: 'expense', amount: 210000, accountId: 'acc',
        categoryId: 'food', occurredAt: t + 60, note: 'Bread & beans');

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(oldDb.accounts, account);
        batch.insert(oldDb.categories, category);
        batch.insert(oldDb.cycles, cycle);
        batch.insert(oldDb.entries, entry);
      },
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.accounts).get(), [isA<v2.AccountsData>().having((a) => a.name, 'name', 'Access')]);
        final e = await newDb.select(newDb.entries).getSingle();
        expect((e.amount, e.note, e.accountId), (210000, 'Bread & beans', 'acc'));
        expect(await newDb.select(newDb.cycles).get(), hasLength(1));
        // The new table exists and accepts rows.
        await newDb.into(newDb.budgets).insert(v2.BudgetsCompanion.insert(
            id: 'b1', createdAt: t, updatedAt: t, categoryId: 'food', periodKey: 'cycle:c1', limitAmount: 5000000));
        expect(await newDb.select(newDb.budgets).get(), hasLength(1));
      },
    );
  });

  // Accounts gained two goal columns; existing accounts keep everything and
  // simply have no goal.
  test('migration from v2 to v3 keeps accounts, with no goal set', () async {
    const t = 1795000000;
    const account = v2.AccountsData(
        id: 'acc', createdAt: t, updatedAt: t, name: 'PiggyVest', kind: 'savings',
        openingBalance: 70000000, openingAt: t, colorValue: 0xFFDB2777, archived: 0, sortOrder: 0);
    await verifier.testWithDataIntegrity(
      oldVersion: 2,
      newVersion: 3,
      createOld: v2.DatabaseAtV2.new,
      createNew: v3.DatabaseAtV3.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) => batch.insert(oldDb.accounts, account),
      validateItems: (newDb) async {
        final a = await newDb.select(newDb.accounts).getSingle();
        expect((a.name, a.openingBalance, a.goalTarget, a.goalDueAt), ('PiggyVest', 70000000, null, null));
      },
    );
  });

  // Accounts gained an investment type; existing investments keep their
  // platform and balance and simply have no type yet.
  test('migration from v3 to v4 keeps investments, with no type set', () async {
    const t = 1795000000;
    const account = v3.AccountsData(
        id: 'inv', createdAt: t, updatedAt: t, name: 'US stocks', kind: 'investment', institution: 'Bamboo',
        openingBalance: 20000000, openingAt: t, colorValue: 0xFF7C3AED, archived: 0, sortOrder: 0);
    await verifier.testWithDataIntegrity(
      oldVersion: 3,
      newVersion: 4,
      createOld: v3.DatabaseAtV3.new,
      createNew: v4.DatabaseAtV4.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) => batch.insert(oldDb.accounts, account),
      validateItems: (newDb) async {
        final a = await newDb.select(newDb.accounts).getSingle();
        expect((a.institution, a.openingBalance, a.investmentType), ('Bamboo', 20000000, null));
      },
    );
  });

  // Accounts gained "count in total"; every existing account still counts.
  test('migration from v4 to v5 keeps every account in the total', () async {
    const t = 1795000000;
    const account = v4.AccountsData(
        id: 'inv', createdAt: t, updatedAt: t, name: 'US stocks', kind: 'investment', institution: 'Bamboo',
        investmentType: 'US stocks', openingBalance: 20000000, openingAt: t, colorValue: 0xFF7C3AED, archived: 0,
        sortOrder: 0);
    await verifier.testWithDataIntegrity(
      oldVersion: 4,
      newVersion: 5,
      createOld: v4.DatabaseAtV4.new,
      createNew: v5.DatabaseAtV5.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) => batch.insert(oldDb.accounts, account),
      validateItems: (newDb) async {
        final a = await newDb.select(newDb.accounts).getSingle();
        expect((a.investmentType, a.openingBalance, a.countInTotal), ('US stocks', 20000000, 1));
      },
    );
  });
}
