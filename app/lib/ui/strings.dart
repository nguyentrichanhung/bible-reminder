abstract final class S {
  static const tabs = ['Today', 'Journal', 'Album', 'Community'];
  static const cont = 'Continue', save = 'Save', openSettings = 'Open Settings';
  // Start
  static const goalTitle = 'How long do you want to read each day?';
  static const minutes = 'minutes';
  static const goalError = 'Enter a number from 1 to 180';
  static const decrease = 'Decrease by one minute',
      increase = 'Increase by one minute';
  static const readerTitle = 'Where do you read your Bible?';
  static const showAllApps = 'Show all apps', noApps = 'No apps found';
  static String accessTitle(String app) =>
      'Let Bible Reminder see your time in $app';
  static const accessBody =
      'Android calls this Usage access. Only the minutes for the app you picked are counted, and they stay on this phone.';
  static const inSettings = 'In Settings',
      accessPath = 'Bible Reminder → Permit usage access';
  static const notNow = 'Not now';
  static const reminderTitle = 'When should we remind you?';
  static const everyDay = 'every day';
  static const reminderQuiet =
      "On days you've already reached your goal, the reminder stays quiet.";
  static const turnOnReminder = 'Turn on reminder', skip = 'Skip';
  // Today
  static String goalPill(int m) => 'Goal $m min';
  static String perGoal(int goal) => '/ $goal min';
  static String leftToday(int m) => '$m min left today';
  static const goalReached = 'Goal reached';
  static String overGoal(int m) => '$m min over goal';
  static const allowAccess = 'Allow usage access';
  static const notReady = "Today's time isn't ready yet";
  static const cantMeasure = "Can't measure on this device";
  static const reportOnly = 'Shown in your iPhone Screen Time report';
  static const readerMissing = "Your reading app isn't installed",
      chooseApp = 'Choose app';
  static String pieceAway(String title, int piece, String t) =>
      '$title · Piece $piece of 3 · $t away';
  static const allComplete = 'All 12 paintings complete';
  static const thisMonth = 'This month', thisYear = 'This year';
  static const newMilestone = 'New milestone';
  // Milestones
  static String completed(String name) => 'Completed $name';
  static String days(int n) => n == 1 ? '1 day' : '$n days';
  static const ofGoalDays = 'of reaching the daily goal';
  static String hours(int n) => '$n hours';
  static const ofReading = 'of reading';
  // Journal
  static const periods = ['Week', 'Month', 'Year'];
  static String reachedOn(int n) => 'goal reached on ${days(n)}';
  static String goalMinutes(int m) => '$m min';
  static String soFar(String period) => '$period so far';
  static const legend =
      'Filled = goal reached · ring = some reading · plain = no data';
  static const today = 'Today', noData = 'No data', partial = 'partial';
  // Album
  static String albumSummary(int done, String total) =>
      '$done of 12 paintings · $total read';
  static String toGo(String t) => '$t to go';
  static const locked = 'Locked', milestones = 'Milestones';
  static String setPosition(String set, int i) => '$set · $i of 3';
  static String paintingProgress(String title, int n) =>
      '$title, $n of 3 pieces';
  static String completedOn(String date) => 'Completed $date';
  static String toNextPiece(String t) => '$t to the next piece';
  // Settings
  static const settings = 'Settings',
      reading = 'Reading',
      reminder = 'Reminder',
      about = 'About';
  static const dailyGoal = 'Daily goal',
      readingApp = 'Reading app',
      usageAccess = 'Usage access';
  static const on = 'On', off = 'Off';
  static const dailyReminder = 'Daily reminder',
      time = 'Time',
      version = 'Version';
  static const notificationsOff =
      'Notifications are off for Bible Reminder. Turn them on in system settings.';
  // Community
  static const communityUnavailable = 'Community is unavailable right now';
  static const cantReach = "Couldn't reach Community. Try again.";
  static const signInFailed = "Couldn't sign in. Try again.";
  static const joinTitle = 'Share your paintings and milestones';
  static const joinBody = 'Your minutes and goal stay private.';
  static const continueGoogle = 'Continue with Google',
      continueApple = 'Continue with Apple';
  static const profileTitle = 'How should others see you?';
  static const displayName = 'Display name',
      picture = 'Picture',
      join = 'Join Community';
  static const nameHelp =
      '2–24 characters. Your Google name is never shown.';
  static const nameNotAllowed = "This name isn't allowed. Try another.";
  static String nameTooSoon(String date) =>
      'You can change your name again on $date';
  static const nameLocked = "This name can't be changed";
  static String avatarLabel(int i) => 'Picture ${i + 1}';
  static String nameCounter(int n) => '$n/24';
  static const kindPainting = 'completed a painting',
      kindSet = 'completed a set',
      kindMilestone = 'reached a milestone';
  static const reactions = ['Amen', 'Well done', 'Keep going'];
  static String reactionCount(String label, int n) =>
      n == 0 ? label : '$label $n';
  static const hidePost = 'Hide this post', deletePost = 'Delete post';
  static String hidePerson(String name) => 'Hide posts from $name';
  static const share = 'Share', shared = 'Shared';
  static const justNow = 'just now';
  static String minAgo(int n) => '$n min ago';
  static String hoursAgo(int n) => '$n h ago';
  static String daysAgo(int n) => '$n d ago';
  // Settings › Community and Admin
  static const community = 'Community',
      nameAndPicture = 'Name and picture',
      hiddenPeople = 'Hidden people',
      noHiddenPeople = 'No one is hidden',
      unhide = 'Unhide',
      signOut = 'Sign out',
      deleteAccount = 'Delete account',
      cancel = 'Cancel';
  static const deleteTitle = 'Delete your Community account?';
  static const deleteBody =
      'Your name, picture, posts and reactions are removed from our server within 30 days. Your goal, minutes and paintings stay on this phone.';
  static const admin = 'Admin',
      allPosts = 'All posts',
      newest = 'Newest',
      mostHidden = 'Most hidden';
  static String hiddenBy(int n) =>
      n == 1 ? 'Hidden by 1 person' : 'Hidden by $n people';
  static const visible = 'Visible',
      hiddenState = 'Hidden',
      hide = 'Hide',
      delete = 'Delete',
      resetName = 'Reset name',
      lockName = 'Lock name';
  static const lockConfirm =
      "Lock this name? The person won't be able to change it again.";
  static const deletePostConfirm = 'Delete this post for everyone?';
  // Errors and placeholders
  static const cantOpenData = "Can't open the data on this phone";
  static const cantOpenSettings = "Can't open Settings";
  static const cantSave = "Couldn't save. Try again.";
  static const noPosts = 'No posts yet';
}
