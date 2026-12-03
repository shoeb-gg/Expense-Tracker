import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/backup/drive_auth.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/state/backup.dart';

import '../../support/fake_drive.dart';
import '../../support/shots.dart';

class _Auth implements DriveAuth {
  _Auth(this.drive);
  final FakeDrive drive;
  @override
  Future<String> signIn() async => 'me@example.com';
  @override
  Future<String?> token(String email, {required bool interactive}) => drive.token();
  @override
  Future<void> forgetToken(String token) async {}
  @override
  Future<void> signOut() async {}
}

/// Signing in or out swaps the Backup screen's whole page (signed out and
/// signed in are two pages). What happened is still said afterwards: the
/// toast and the "Backups found" question are not lost with the old page
/// (review of 2026-12-03).
void main() {
  setUpAll(loadShotFonts);

  /// Real time for Drive and the zip, until [text] shows (or 3 s pass).
  Future<void> waitFor(WidgetTester tester, Finder text) async {
    for (var i = 0; i < 150 && text.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
  }

  testWidgets('signing in with expenses: "Backed up" shows once the backup is up', (tester) async {
    final db = await sampleDatabase(tester);
    final drive = FakeDrive();
    await pumpApp(
      tester,
      db: db,
      location: Routes.backup,
      overrides: [driveAuthProvider.overrideWithValue(_Auth(drive)), driveHttpProvider.overrideWithValue(drive.client)],
    );
    await tester.tap(find.text('Sign in with Google'));
    await tester.pump();
    final toast = find.text('Backed up to Google Drive');
    await waitFor(tester, toast);
    expect(drive.files, hasLength(1));
    expect(toast, findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await closeApp(tester, db);
  });

  testWidgets('signing out says so', (tester) async {
    final db = await sampleDatabase(tester);
    await pumpApp(
      tester,
      db: db,
      location: Routes.backup,
      overrides: [
        initialBackupStateProvider.overrideWithValue(
          BackupState(email: 'me@example.com', lastBackupAt: DateTime(2026, 10, 18, 9)),
        ),
      ],
    );
    await tester.tap(find.text('Sign out'));
    await settle(tester);
    await tester.tap(find.text('Sign out').last);
    final toast = find.text('Signed out of backup');
    await waitFor(tester, toast);
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(toast, findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await closeApp(tester, db);
  });
}
