/// Sort options available for the anime library.
///
/// This lives outside the feature layer so both the settings repository and
/// the library UI can depend on the same persisted value.
enum LibrarySortOption {
  titleAsc,
  titleDesc,
  recentlyAdded,
  recentlyEdited,
  episodeCount,
}
