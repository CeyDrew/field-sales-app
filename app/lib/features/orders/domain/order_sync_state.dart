/// Where a device order is on its way to the server.
enum OrderSyncState {
  /// Saved locally, waiting in the outbox.
  pending,

  /// Server answered price_changed; the rep must accept or cancel.
  priceChanged,

  /// Server refused it (validation); shown with the reason.
  rejected,

  /// Server has it; row mirrors the server copy.
  synced,

  /// Rep cancelled before it was sent.
  cancelled,
}
