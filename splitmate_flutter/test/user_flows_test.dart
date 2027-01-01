// The main things a person does, through the real screens: tap, type, save, then
// read the balances on screen. Real app, router and database (in memory).

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/domain/group_invite.dart';
import 'package:splitmate_flutter/main.dart';
import 'package:splitmate_flutter/providers/getting_started_provider.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/providers/settings_providers.dart';
import 'package:splitmate_flutter/ui/router.dart';
import 'package:splitmate_flutter/ui/widgets/shared_widgets.dart';

import 'mock_prefs.dart';

class _App {
  _App(this.t, this.db);

  final WidgetTester t;
  final AppDatabase db;
  late final repo = SplitmateRepository(db);

  /// Bounded: pumpAndSettle never returns while a spinner is on screen.
  Future<void> settle() async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(Finder f) async {
    await t.ensureVisible(f);
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(f);
    await settle();
  }

  /// Reading a drift stream once ends on a real timer, which the test clock doesn't run.
  Future<void> realTime() async {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await settle();
  }

  Future<void> tapText(String text) => tap(find.text(text));
  Future<void> tapTip(String tooltip) => tap(find.byTooltip(tooltip));
  Future<void> type(Finder f, String text) async {
    await t.enterText(f, text);
    await settle();
  }

  Future<void> tab(String label) =>
      tap(find.descendant(of: find.byType(SplitMateBottomNav), matching: find.text(label)));

  /// Texts on the page on top, RichText included.
  void shows(String text, [int times = 1]) =>
      expect(find.text(text, findRichText: true), findsNWidgets(times), reason: '"$text"');
  void hides(String text) => expect(find.text(text, findRichText: true), findsNothing, reason: '"$text"');

  Future<void> start() async {
    final prefs = await mockPrefs();
    await t.runAsync(() async {
      await repo.seedIfEmpty(sample: false);
      await decideGettingStarted(prefs, repo);
      // drift keeps a finished stream for a moment; reused from the test's zone it never updates.
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    appRouter.go(Routes.groups);
    await t.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db), sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const SplitMateApp(),
    ));
    await settle();
  }

  Future<void> addFriend(String name) async {
    await tab('Friends');
    await tapTip('Add person');
    final dialog = find.byType(AlertDialog);
    await type(find.descendant(of: dialog, matching: find.byType(TextField)), name);
    await tap(find.descendant(of: dialog, matching: find.widgetWithText(FilledButton, 'Add Person')));
  }

  /// You + [friends] in a new group; ends on the group's page.
  Future<void> createGroup(String name, {required List<String> friends}) async {
    await tab('Groups');
    await tapTip('Create group');
    await type(find.byType(TextField).first, name);
    for (final f in friends) {
      final row = find.ancestor(of: find.text(f), matching: find.byType(Row)).first;
      await tap(find.descendant(of: row, matching: find.byType(Checkbox)));
    }
    await tap(find.widgetWithText(FilledButton, 'Create Group'));
  }

  Future<void> goaWithAshaAndBob() async {
    await start();
    await addFriend('Asha');
    await addFriend('Bob');
    await createGroup('Goa', friends: ['Asha', 'Bob']);
  }

  Finder get _fab => find.widgetWithText(FloatingActionButton, 'Add expense').hitTestable();

  /// Fills the form opened by the button on the current page; [save] taps the check.
  Future<void> expense(String description, String amount, {bool save = true}) async {
    await tap(_fab);
    await type(find.byKey(const Key('descriptionField')), description);
    await type(find.byKey(const Key('amountField')), amount);
    if (save) await saveExpense();
  }

  Future<void> saveExpense() => tap(find.byKey(const Key('saveExpenseButton')));

  /// Opens "Adjust split" on [tabName], types one value per person and confirms.
  Future<void> split(String tabName, List<String> values) async {
    await tap(find.byKey(const Key('splitButton')));
    await tap(find.descendant(of: find.byType(TabBar), matching: find.text(tabName)));
    for (var i = 0; i < values.length; i++) {
      await type(find.byType(TextField).at(i), values[i]);
    }
    await tap(find.byKey(const Key('adjustSplitConfirm')));
  }

  Future<void> back() => tap(find.byTooltip('Back').hitTestable());

  Future<void> stop() async {
    appRouter.go(Routes.groups);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() async => db.close());

  void flow(String name, Future<void> Function(_App app) body) {
    testWidgets(name, (tester) async {
      tester.view.physicalSize = const Size(800, 2400); // tall, so lists build every row
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // No contacts plugin in tests; an empty answer is what a phone without permission gives.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('flutter_contacts'), (_) async => null);
      final app = _App(tester, db);
      try {
        await body(app);
      } catch (_) {
        // What was on screen, so a failure can be read from the log.
        debugPrint('On screen: ${tester.widgetList<Text>(find.byType(Text).hitTestable()).map((w) => w.data ?? w.textSpan?.toPlainText()).join(' | ')}');
        rethrow;
      } finally {
        await app.stop(); // a failed test that leaves the app running blocks the ones after it
      }
    });
  }

  flow('first start: add friends, make a group, split 100 between three', (app) async {
    await app.start();
    app.shows('0 of 3');
    await app.addFriend('Asha');
    await app.addFriend('Bob');
    await app.createGroup('Goa', friends: ['Asha', 'Bob']);
    await app.expense('Dinner', '100');

    app.shows('You are owed');
    app.shows('₹66.66', 2); // the card, and "you lent" on the expense
    app.shows('₹33.33', 2); // Asha and Bob; the extra paisa is mine
    app.shows('You paid ₹100.00');
    await app.back();
    app.shows('you are owed ₹66.66');
  });

  group('split 100 between you, Asha and Bob', () {
    for (final (tab, typed, shares, owed) in [
      ('Unequally', ['20.5', '30.25', '49.25'], ['₹20.50', '₹30.25', '₹49.25'], '₹79.50'),
      ('By percentages', ['50', '30', '20'], ['₹50.00', '₹30.00', '₹20.00'], '₹50.00'),
      ('By shares', ['3', '2', '2'], ['₹42.86', '₹28.57', '₹28.57'], '₹57.14'),
      ('By adjustment', ['', '20', ''], ['₹26.67', '₹46.67', '₹26.66'], '₹73.33'),
    ]) {
      flow(tab, (app) async {
        await app.goaWithAshaAndBob();
        await app.expense('Hotel', '100', save: false);
        await app.split(tab, typed);
        await app.saveExpense();
        app.shows(owed, 2);
        await app.tapText('Hotel');
        for (final share in shares.toSet()) {
          app.shows(share, shares.where((s) => s == share).length);
        }
      });
    }
  });

  flow('two people pay one expense', (app) async {
    await app.goaWithAshaAndBob();
    await app.expense('Boat', '100', save: false);
    await app.tap(find.byKey(const Key('paidByButton')));
    await app.tapText('Multiple people');
    await app.type(find.byType(TextField).at(0), '60');
    await app.type(find.byType(TextField).at(1), '50');
    app.shows('₹10.00 more than the total');
    await app.type(find.byType(TextField).at(1), '40');
    await app.tapTip('Done');
    app.shows('2 people');
    await app.saveExpense();

    app.shows('2 people paid ₹100.00');
    app.shows('₹26.66', 3); // card, Bob's row, the expense
    await app.tapText('All balances');
    app.shows('Bob owes you');
    app.shows('₹26.66');
    app.shows('Bob owes Asha');
    app.shows('₹6.67');
    await app.back();
    await app.tapText('Boat');
    app.shows('paid ₹60.00');
    app.shows('paid ₹40.00');
  });

  flow('edit an expense, delete it, take the delete back', (app) async {
    await app.goaWithAshaAndBob();
    await app.expense('Dinner', '100');
    await app.tapText('Dinner');
    await app.tapTip('Edit expense');
    await app.type(find.byKey(const Key('amountField')), '200');
    await app.saveExpense();
    app.shows('₹66.67', 2);
    app.shows('₹66.66');
    await app.back();
    app.shows('₹133.33', 2);

    await app.tapText('Dinner');
    await app.tapTip('Delete expense');
    await app.tap(find.widgetWithText(ElevatedButton, 'Delete'));
    app.shows('You are all settled up in this group');
    for (var i = 0; i < 50 && find.text('Undo').evaluate().isEmpty; i++) {
      await app.t.pump(const Duration(milliseconds: 200)); // older messages go first
    }
    await app.settle();
    await app.tapText('Undo');
    app.shows('₹133.33', 2);
  });

  flow('leaving an edit after changing only the split asks first', (app) async {
    await app.goaWithAshaAndBob();
    await app.expense('Dinner', '100');
    await app.tapText('Dinner');
    await app.tapTip('Edit expense');
    await app.split('By shares', ['3', '2', '2']);
    await app.back();
    app.shows('Discard your changes?');
    await app.tapText('Keep editing');
    await app.saveExpense();
    app.shows('₹42.86');
  });

  flow('settle part of a debt in a group, change the payment, then settle everything', (app) async {
    await app.goaWithAshaAndBob();
    await app.expense('Dinner', '100');
    await app.tap(find.text('₹33.33').first); // Asha
    app.shows('Asha paid you');
    app.shows('Balance will be fully settled');
    await app.type(find.byType(TextField).first, '20');
    app.shows('₹13.33 will remain');
    await app.tap(find.widgetWithText(FilledButton, 'Record payment'));
    app.shows('₹46.66');
    app.shows('₹13.33');

    await app.tapText('Asha paid You');
    await app.type(find.byType(TextField).first, '10');
    await app.tap(find.byKey(const Key('saveSettlementButton')));
    app.shows('₹23.33');
    app.shows('₹56.66');

    await app.tapText('Asha paid You');
    await app.tap(find.byKey(const Key('deleteSettlementButton')));
    await app.tap(find.widgetWithText(TextButton, 'Delete'));
    app.shows('₹33.33', 2);

    for (var i = 0; i < 2; i++) {
      await app.tap(find.text('₹33.33').at(i)); // the last debt is also the total above it
      await app.tap(find.widgetWithText(FilledButton, 'Record payment'));
    }
    app.shows('You are all settled up in this group');
  });

  flow('settle with a friend across a group and a one-off expense', (app) async {
    await app.goaWithAshaAndBob();
    await app.expense('Dinner', '100');
    await app.back();
    await app.tab('Friends');
    await app.tapText('Asha');
    await app.expense('Taxi', '50.01');
    app.shows('₹58.33');
    app.shows('₹33.33');
    app.shows('₹25.00');

    await app.tapText('Non-group expenses');
    app.hides('This group was deleted');
    app.shows('₹25.00', 2); // the total and Asha's row
    await app.back();

    await app.tapText('Settle Up');
    await app.type(find.byType(TextField).first, '40');
    app.shows('₹18.33 will remain');
    await app.tap(find.widgetWithText(FilledButton, 'Record payment'));
    app.shows('₹18.33', 2);
    app.hides('Goa');
    await app.tapText('Settle Up');
    await app.tap(find.widgetWithText(FilledButton, 'Record payment'));
    app.shows('You and Asha are settled up');
  });

  flow('money received beyond the debt becomes a debt the other way', (app) async {
    await app.start();
    await app.addFriend('Asha');
    await app.tapText('Asha');
    await app.expense('Books', '100');
    app.shows('₹50.00', 2);
    await app.tapText('Add Money');
    await app.type(find.byType(TextField).first, '70');
    expect(find.textContaining('will remain'), findsNothing);
    await app.tapText('Record ₹70.00 Received');
    app.shows('You owe Asha', 2);
    app.shows('₹20.00', 2);
  });

  flow('simplify debts and rename a group', (app) async {
    await app.goaWithAshaAndBob();
    await app.expense('Hotel', '90', save: false);
    await app.tap(find.byKey(const Key('paidByButton')));
    await app.tap(find.widgetWithText(ListTile, 'Asha'));
    await app.saveExpense();
    await app.expense('Food', '60');
    app.shows('₹20.00'); // Bob owes you
    app.shows('₹10.00', 2); // card, and you owe Asha

    await app.tapTip('Group settings');
    await app.tap(find.byType(Switch));
    await app.type(find.byType(TextField).first, 'Goa 2026');
    await app.tapText('Save changes');
    await app.settle();
    if (find.text('Simplified').evaluate().isEmpty) await app.back();
    app.shows('Goa 2026');
    app.shows('Simplified');
    app.shows('₹20.00', 0);
    app.shows('₹10.00', 2);
    await app.tapText('All balances');
    app.shows('Bob owes you');
    app.shows('Bob owes Asha');
    app.shows('₹40.00');
    app.shows('You get back ₹10.00 in total');
  });

  flow('a guest becomes a member, leaves, and the settled group is deleted', (app) async {
    await app.start();
    await app.addFriend('Asha');
    await app.addFriend('Chirag');
    await app.createGroup('Goa', friends: ['Asha']);
    await app.expense('Lunch', '100', save: false);
    await app.tap(find.widgetWithText(TextField, 'Add more...'));
    await app.tap(find.widgetWithText(ListTile, 'Chirag'));
    app.shows('Chirag · guest');
    await app.saveExpense();
    app.shows('Guests');
    app.shows('owes you ₹33.33');

    await app.tapText('Add to group');
    app.hides('Guests');
    app.shows('3 people');
    app.shows('₹66.66', 2);

    await app.tapTip('Group settings');
    app.shows('Asha owes you ₹33.33');
    app.shows('Chirag owes you ₹33.33');
    app.shows('Asha owes you ₹33.33\nChirag owes you ₹33.33');
    app.shows('Settle up', 2);
    expect(find.byTooltip('Remove Chirag'), findsNothing);
    await app.back();
    for (var i = 0; i < 2; i++) {
      await app.tap(find.text('₹33.33').at(i)); // the last debt is also the total above it
      await app.tap(find.widgetWithText(FilledButton, 'Record payment'));
    }
    await app.tapTip('Group settings');
    await app.tapTip('Remove Chirag');
    await app.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Remove')));
    expect(find.byTooltip('Remove Chirag'), findsNothing);

    await app.tapText('Delete group');
    await app.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Delete group')));
    expect(find.byType(SplitMateBottomNav), findsOneWidget);
    app.hides('Goa');
  });

  flow('a one-off expense with someone new', (app) async {
    await app.goaWithAshaAndBob();
    await app.back();
    await app.t.pump(const Duration(seconds: 5)); // "Group created" covers the button until it goes
    await app.settle();
    await app.tap(app._fab); // opens with the people picker showing
    await app.type(find.byType(TextField).first, 'Dev');
    await app.tapText('Add "Dev" as a new person');
    await app.type(find.byKey(const Key('descriptionField')), 'Tea');
    await app.type(find.byKey(const Key('amountField')), '50.01');
    await app.saveExpense();
    app.shows('you are owed ₹25.00');
    await app.tapText('Non-group expenses');
    app.shows('Dev');
    app.shows('₹25.00', 2);
  });

  flow('someone added to the group in settings is in the next expense', (app) async {
    await app.start();
    await app.addFriend('Asha');
    await app.addFriend('Bob');
    await app.createGroup('Goa', friends: ['Asha']);
    await app.tapTip('Group settings');
    await app.tapText('Add member');
    await app.tapText('Bob');
    await app.back();
    app.shows('3 people');
    await app.expense('Dinner', '90');
    app.shows('₹30.00', 2);
    app.shows('₹60.00', 2);
  });

  flow('join a group from an offline invite, then go back', (app) async {
    await app.start();
    final payload = encodeGroupInvite(const GroupInvite(
        name: 'Goa', type: 'Trip', icon: 'beach', members: [InviteMember(name: 'Asha'), InviteMember(name: 'You')]))!;
    appRouter.go(Routes.joinGroup(payload: payload));
    await app.settle();
    await app.tap(find.widgetWithText(FilledButton, 'Create group'));
    await app.realTime();
    app.shows('2 people');
    await app.back();
    expect(find.byType(SplitMateBottomNav), findsOneWidget);
    app.shows('Goa');
  });

  flow('debts that cancel out are not "settled up"', (app) async {
    await app.goaWithAshaAndBob();
    await app.expense('Taxi', '30', save: false); // I owe Asha 30
    await app.tap(find.byKey(const Key('paidByButton')));
    await app.tap(find.widgetWithText(ListTile, 'Asha'));
    await app.split('Unequally', ['30', '0', '0']);
    await app.saveExpense();
    await app.expense('Tea', '30', save: false); // Bob owes me 30
    await app.split('Unequally', ['0', '0', '30']);
    await app.saveExpense();
    // The "saved" SnackBar has a button, so it stays 6 s and would cover the filter menu.
    await app.t.pump(const Duration(seconds: 6));
    await app.settle();
    app.shows('You owe as much as you are owed');
    app.hides('You are all settled up in this group');

    await app.back();
    app.shows('you owe as much as you are owed');
    for (final filter in ['Groups you owe', 'Groups that owe you']) {
      await app.tapTip('Filter groups');
      await app.tap(find.text(filter).last);
      app.shows('Goa');
    }
  });

  flow('swapping the group keeps the guest and drops the old members', (app) async {
    await app.start();
    await app.addFriend('Asha');
    await app.addFriend('Bob');
    await app.addFriend('Chirag');
    await app.createGroup('Pune', friends: ['Bob']);
    await app.back();
    await app.createGroup('Goa', friends: ['Asha']);
    await app.expense('Lunch', '90', save: false);
    final names = find.widgetWithText(TextField, 'Add more...');
    await app.tap(names);
    await app.tap(find.widgetWithText(ListTile, 'Chirag'));
    await app.tap(names);
    await app.tap(find.widgetWithText(ListTile, 'Pune'));
    app.shows('Chirag · guest');
    app.hides('Asha · guest');
    await app.saveExpense();
    await app.back();
    await app.tapText('Pune');
    app.shows('₹30.00', 2); // Bob and Chirag
  });

  flow('closing the search shows every group and friend again', (app) async {
    await app.goaWithAshaAndBob();
    await app.back();
    await app.tapTip('Search groups');
    await app.type(find.byType(TextField), 'zzz');
    app.hides('Goa');
    await app.tapTip('Search groups');
    app.shows('Goa');
    await app.tab('Friends');
    await app.tapTip('Search friends');
    await app.type(find.byType(TextField), 'ash');
    app.hides('Bob');
    await app.tapTip('Search friends');
    app.shows('Bob');
  });

  flow('a second invite link replaces the first', (app) async {
    await app.start();
    String link(String name) => Routes.joinGroup(
        payload: encodeGroupInvite(
            GroupInvite(name: name, type: 'Trip', icon: 'beach', members: const [InviteMember(name: 'Asha')]))!);
    appRouter.go(link('Goa'));
    await app.settle();
    app.shows('Goa');
    appRouter.go(link('Pune'));
    await app.settle();
    app.shows('Pune');
    app.hides('Goa');
  });

  flow('a friend who owes someone else cannot be deleted, and the message says why', (app) async {
    await app.goaWithAshaAndBob();
    await app.expense('Taxi', '30', save: false);
    await app.tap(find.byKey(const Key('paidByButton')));
    await app.tap(find.widgetWithText(ListTile, 'Asha'));
    await app.split('Unequally', ['0', '0', '30']);
    await app.saveExpense();
    await app.back();
    await app.tab('Friends');
    await app.tapText('Bob');
    await app.tapTip('More options');
    await app.tapText('Delete friend');
    await app.tap(find.widgetWithText(FilledButton, 'Delete'));
    app.shows('Bob still has an unsettled balance with someone else. See All balances in your groups.');
  });
}
