import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:spill_the_bills/backup/drive_auth.dart';

/// Google's sign-in, answering as the Android plugin does.
class _Platform extends GoogleSignInPlatform {
  /// What a token request throws; null gives [token].
  GoogleSignInException? error;

  /// The token Google gives; null means "sign in again" (no screens allowed).
  String? token;

  @override
  Future<void> init(InitParameters params) async {}

  @override
  Future<AuthenticationResults?>? attemptLightweightAuthentication(AttemptLightweightAuthenticationParameters params) =>
      null;

  @override
  bool supportsAuthenticate() => true;

  @override
  Future<AuthenticationResults> authenticate(AuthenticateParameters params) => throw UnimplementedError();

  @override
  bool authorizationRequiresUserInteraction() => false;

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
    ClientAuthorizationTokensForScopesParameters params,
  ) async {
    final e = error;
    if (e != null) throw e;
    final t = token;
    return t == null ? null : ClientAuthorizationTokenData(accessToken: t);
  }

  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(
    ServerAuthorizationTokensForScopesParameters params,
  ) async => null;

  @override
  Future<void> signOut(SignOutParams params) async {}

  @override
  Future<void> disconnect(DisconnectParams params) async {}
}

/// The daily backup asks Google for a token without showing anything. Only
/// "no token" means the user has to sign in again; an error is a passing
/// one (no network, Play services busy), so the daily backup tries again
/// later instead of stopping until the user signs in (review of 2026-12-03).
void main() {
  late _Platform google;

  setUp(() {
    google = _Platform();
    GoogleSignInPlatform.instance = google;
  });

  test('a token when Google gives one', () async {
    google.token = 'abc';
    expect(await GoogleDriveAuth().token('me@example.com', interactive: false), 'abc');
  });

  test('no token: sign in again', () async {
    expect(await GoogleDriveAuth().token('me@example.com', interactive: false), isNull);
  });

  test('an error without the screens is a failed try, not "sign in again"', () async {
    google.error = const GoogleSignInException(code: GoogleSignInExceptionCode.unknownError, description: 'network');
    await expectLater(
      GoogleDriveAuth().token('me@example.com', interactive: false),
      throwsA(isA<BackupSignInFailed>()),
    );
  });

  test('closing the screen when it was shown is still a cancel', () async {
    google.error = const GoogleSignInException(code: GoogleSignInExceptionCode.canceled);
    await expectLater(GoogleDriveAuth().token('me@example.com', interactive: true), throwsA(isA<BackupCancelled>()));
  });
}
