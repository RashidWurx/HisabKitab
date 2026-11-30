/// Enums stored as text in the database (via Drift `textEnum`).
/// Never rename a value without a migration.
enum SourceType { job, freelance, business, other }

enum PayScheduleType { monthly, weekly, everyNDays, irregular }

enum ActiveStatus { active, inactive }

enum AccountType { bank, mobileWallet, cash, onlineWallet, savings, other }

enum CategoryKind { expense, income }

enum TransactionType {
  income,
  expense,
  transfer,
  lendOut,
  borrowIn,
  repayIn,
  repayOut,

  /// 3rd party money coming into / leaving an account. Never income or
  /// expense.
  passIn,
  passOut,

  /// Old money (from before the app) added to / taken out of an account.
  /// Never income or expense.
  oldIn,
  oldOut,
}

/// How the amount of an expected-income due is decided.
enum AmountMode {
  fixed,

  /// A percentage of a total that is only known when the money arrives.
  percentage,

  /// Not known until the money arrives.
  open,
}

enum OldKind { lent, borrowed }

enum OldEntryKind {
  /// The old amount itself, when it was added to an account.
  opening,

  /// Part (or all) of it returned.
  settlement,
}

/// One step in the history of a 3rd party record.
enum PassEntryKind {
  /// Lender to the user's account.
  takenIn,

  /// User's account to the person it was borrowed for.
  givenOut,

  /// Straight from the lender to that person.
  lentDirect,

  /// That person back into the user's account.
  collected,

  /// User's account back to the lender.
  repaid,

  /// Straight from that person back to the lender.
  returnedDirect,
}

enum DueKind { expectedIncome, lent, borrowed }

enum DueEventType {
  created,
  payment,
  extended,
  note,
  reminderChanged,
  amountEdited,
  cancelled,
  settled,
  paymentEdited,
  paymentDeleted,
}

enum BillingUnit { day, week, month, year }

enum SubscriptionStatus { active, paused, cancelled }

enum ReminderRepeat { none, daily, weekly, monthly, everyNDays }
