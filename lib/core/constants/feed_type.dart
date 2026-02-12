/// Identifies which tab / algorithm the feed belongs to.
enum FeedType {
  following('following'),
  forYou('for_you');

  const FeedType(this.value);
  final String value;
}
