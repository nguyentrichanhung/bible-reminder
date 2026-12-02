/// The Community server boundary. Deliberately free of Flutter and Supabase
/// imports so screens and test fakes depend on this file alone.
library;

enum Reaction { amen, wellDone, keepGoing }

enum AdminSort { newest, mostHidden }

enum CommunityFailure {
  unavailable,
  signedOut,
  noProfile,
  nameLength,
  nameNotAllowed,
  nameTooSoon,
  nameLocked,
  alreadyPosted,
  notAllowed,
  unknown,
}

class CommunityException implements Exception {
  const CommunityException(this.failure, {this.retryAt});

  final CommunityFailure failure;

  /// Set only for [CommunityFailure.nameTooSoon].
  final DateTime? retryAt;
}

class Profile {
  const Profile({
    required this.id,
    required this.name,
    required this.avatar,
    required this.isAdmin,
    required this.nameLocked,
    required this.nameChangedAt,
  });

  final String id;
  final String name;
  final int avatar;
  final bool isAdmin;
  final bool nameLocked;
  final DateTime? nameChangedAt;
}

class FeedPost {
  const FeedPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.authorAvatar,
    required this.code,
    required this.createdAt,
    required this.counts,
    required this.mine,
    required this.isMine,
  });

  final String id;
  final String authorId;
  final String authorName;
  final int authorAvatar;
  final String code;
  final DateTime createdAt;
  final Map<Reaction, int> counts;
  final Reaction? mine;
  final bool isMine;

  FeedPost copyWith({Map<Reaction, int>? counts, Reaction? Function()? mine}) =>
      FeedPost(
        id: id,
        authorId: authorId,
        authorName: authorName,
        authorAvatar: authorAvatar,
        code: code,
        createdAt: createdAt,
        counts: counts ?? this.counts,
        mine: mine == null ? this.mine : mine(),
        isMine: isMine,
      );
}

class FeedCursor {
  const FeedCursor({required this.createdAt, required this.id});

  final DateTime createdAt;
  final String id;
}

/// One page of the feed: the rows this build can show, plus the server's own
/// count and last row, so paging follows the server page (R32).
class FeedPage {
  const FeedPage({
    required this.posts,
    required this.rawCount,
    required this.cursor,
  });

  final List<FeedPost> posts;

  /// The rows the server returned, including codes this build drops.
  final int rawCount;

  /// Where the next page starts: the last raw row's cursor.
  final FeedCursor? cursor;
}

class HiddenPerson {
  const HiddenPerson({
    required this.id,
    required this.name,
    required this.avatar,
  });

  final String id;
  final String name;
  final int avatar;
}

class AdminPost {
  const AdminPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.code,
    required this.createdAt,
    required this.hiddenByAdmin,
    required this.hiddenBy,
    required this.authorNameLocked,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String code;
  final DateTime createdAt;
  final bool hiddenByAdmin;
  final bool authorNameLocked;
  final int hiddenBy;

  AdminPost copyWith({
    String? authorName,
    bool? hiddenByAdmin,
    bool? authorNameLocked,
  }) => AdminPost(
    id: id,
    authorId: authorId,
    authorName: authorName ?? this.authorName,
    code: code,
    createdAt: createdAt,
    hiddenByAdmin: hiddenByAdmin ?? this.hiddenByAdmin,
    hiddenBy: hiddenBy,
    authorNameLocked: authorNameLocked ?? this.authorNameLocked,
  );
}

abstract interface class CommunityApi {
  Future<FeedPage> feed({FeedCursor? before, int limit = 20});
  Future<Profile?> myProfile();
  Future<Profile> setProfile(
    String caller, {
    required String name,
    required int avatar,
  });
  Future<Set<String>> myPostCodes();
  Future<void> createPost(String caller, String code);
  Future<void> deletePost(String caller, String postId);
  Future<void> react(String caller, String postId, Reaction? reaction);
  Future<void> hidePost(String caller, String postId);
  Future<void> hidePerson(String caller, String userId);
  Future<void> unhidePerson(String caller, String userId);
  Future<List<HiddenPerson>> hiddenPeople();
  Future<void> deleteAccount(String caller);
  Future<List<AdminPost>> adminPosts({
    required AdminSort sort,
    int offset = 0,
    int limit = 50,
  });
  Future<void> adminSetHidden(String caller, String postId, bool hidden);
  Future<void> adminDeletePost(String caller, String postId);
  Future<String> adminResetName(
    String caller,
    String userId, {
    required bool lock,
  });
}
