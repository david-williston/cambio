import 'package:cambio/logic/feedback.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final env = feedbackEnvironment(
    version: '0.1.0',
    build: '1',
    platform: 'android',
    osVersion: 'Linux 6.1 & more',
    home: 'CAD',
    foreign: 'JPY',
    rateDate: '2026-11-30',
  );

  test('bug link has the template and an encoded environment', () {
    final u = feedbackUri(FeedbackKind.bug, env);
    expect(u.host, 'github.com');
    expect(u.path, '/david-williston/cambio/issues/new');
    expect(u.queryParameters['template'], 'bug_report.yml');
    expect(u.queryParameters['title'], '');
    expect(u.queryParameters['environment'], env);
    expect(u.toString(), contains('Cambio+0.1.0+%281%29'));
    expect(u.toString(), contains('%26')); // the & is encoded
    expect(env, contains('Pair: CAD to JPY'));
    expect(env, contains('2026-11-30'));
  });

  test('idea link uses the idea template', () {
    final u = feedbackUri(FeedbackKind.idea, env);
    expect(u.queryParameters['template'], 'idea.yml');
  });

  test('mailto link encodes subject and body, ending in a blank line', () {
    final u = feedbackMailto('a@b.com', 'Cambio feedback', env);
    final t = u.toString();
    expect(t, startsWith('mailto:a@b.com?subject=Cambio%20feedback&body='));
    expect(t, contains('Cambio%200.1.0%20(1)'));
    expect(t, endsWith('%0A%0A'));
    expect(u.queryParameters['body'], '$env\n\n');
  });
}
