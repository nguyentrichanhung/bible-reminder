import 'package:material_ui/material_ui.dart';

import '../community/community_api.dart';
import '../community/community_auth.dart';
import '../community/community_controller.dart';
import '../ui/editorial_theme.dart';
import '../ui/strings.dart';
import 'profile_screen.dart';

/// True once the person is a member, signing in and creating a profile on the
/// way there. A [provider] signs in with that provider directly instead of
/// asking in the provider sheet (R18).
Future<bool> ensureMember(
  BuildContext context,
  CommunityController controller, {
  SignInProvider? provider,
}) async {
  var state = controller.state;
  if (state == CommunityState.signedOut) {
    final choice =
        provider ?? await _chooseProvider(context, controller.providers);
    if (choice == null) return false;
    final bool signedIn;
    try {
      signedIn = await controller.signIn(choice);
    } on CommunityException {
      if (!context.mounted) return false;
      _report(context, S.signInFailed);
      return false;
    }
    if (!signedIn) return false;
    if (!context.mounted) return false;
    state = controller.state;
  }
  if (state == CommunityState.needsProfile) {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ProfileScreen(controller: controller)),
    );
    return saved ?? false;
  }
  if (state == CommunityState.member) return true;
  if (context.mounted) _report(context, S.communityUnavailable);
  return false;
}

/// Posts [code] after starting Community and making the person a member, in
/// that order (R19). A failure the signed-out state did not cause shows
/// [S.cantReach]; the caller reads [CommunityController.postedCodes] for the
/// label.
Future<void> shareMilestone(
  BuildContext context,
  CommunityController controller,
  String code,
) async {
  await controller.retryStart();
  if (!context.mounted) return;
  if (controller.state == CommunityState.unavailable) {
    _report(context, S.cantReach);
    return;
  }
  // A tap that joins Community posts nothing: the person taps again (R29).
  final member = controller.state == CommunityState.member;
  if (!await ensureMember(context, controller)) return;
  if (!context.mounted) return;
  if (!member) return;
  try {
    await controller.share(code);
  } on CommunityException catch (error) {
    if (!context.mounted) return;
    if (error.failure != CommunityFailure.signedOut) {
      _report(context, S.cantReach);
    }
  }
}

void _report(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<SignInProvider?> _chooseProvider(
  BuildContext context,
  List<SignInProvider> providers,
) => showModalBottomSheet<SignInProvider>(
  context: context,
  backgroundColor: Palette.tile,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(S.joinTitle, style: TypeStyles.title),
          const SizedBox(height: 8),
          Text(
            S.joinBody,
            style: TypeStyles.body.copyWith(color: Palette.muted),
          ),
          const SizedBox(height: 24),
          for (final provider in providers) ...[
            FilledButton(
              onPressed: () => Navigator.of(context).pop(provider),
              child: Text(
                provider == SignInProvider.apple
                    ? S.continueApple
                    : S.continueGoogle,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    ),
  ),
);
