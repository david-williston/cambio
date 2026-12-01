/// Builds the GitHub "new issue" link that the feedback buttons open in the
/// browser. No token and no API: GitHub issue forms prefill a field from the
/// query parameter named after its `id`. Nothing personal goes in it.
enum FeedbackKind {
  bug('bug_report.yml'),
  idea('idea.yml');

  const FeedbackKind(this.template);
  final String template;
}

/// What the "environment" field is prefilled with.
String feedbackEnvironment({
  required String version,
  required String build,
  required String platform,
  required String osVersion,
  required String home,
  required String foreign,
  String? rateDate,
}) {
  final lines = [
    'Cambio $version ($build)',
    '$platform $osVersion',
    'Pair: $home to $foreign',
    if (rateDate != null && rateDate.isNotEmpty) 'Rates as of: $rateDate',
  ];
  return lines.join('\n');
}

Uri feedbackUri(FeedbackKind kind, String environment) => Uri.https(
  'github.com',
  '/david-williston/cambio/issues/new',
  {'template': kind.template, 'title': '', 'environment': environment},
);

/// A mailto: link with the environment block and a blank line for the message.
/// Built by hand so spaces are %20 (Uri's query encoding would use "+", which
/// mail apps show literally).
Uri feedbackMailto(String address, String subject, String environment) {
  String enc(String s) => Uri.encodeComponent(s);
  return Uri.parse(
    'mailto:$address?subject=${enc(subject)}&body=${enc('$environment\n\n')}',
  );
}
