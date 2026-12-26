import 'dart:io';

import 'package:test/test.dart';

import 'project.dart';

String read(String path) => File(path).readAsStringSync();

void main() {
  group('community files', () {
    for (final f in [
      'README.md',
      'LICENSE',
      'CHANGELOG.md',
      'CONTRIBUTING.md',
      'CODE_OF_CONDUCT.md',
      'SECURITY.md',
      'SUPPORT.md',
      'AGENTS.md',
      '.github/CODEOWNERS',
      '.github/pull_request_template.md',
      '.github/dependabot.yml',
      '.github/ISSUE_TEMPLATE/bug_report.yml',
      '.github/ISSUE_TEMPLATE/feature_request.yml',
      '.github/ISSUE_TEMPLATE/config.yml',
      'example/README.md',
      'example/laws/wallet_test.dart',
    ]) {
      test('$f exists and is not empty', () {
        expect(File(f).existsSync(), isTrue);
        expect(read(f).trim(), isNotEmpty);
      });
    }

    test('the licence is MIT', () {
      expect(read('LICENSE'), contains('MIT License'));
    });

    test('the changelog has an Unreleased section', () {
      expect(read('CHANGELOG.md'), contains('## [Unreleased]'));
    });
  });

  group('pubspec.yaml', () {
    final text = read('pubspec.yaml');

    test('it names the repository and the issue tracker', () {
      expect(text, contains('repository: https://github.com/quodlex/'));
      expect(text, contains('issue_tracker: https://github.com/quodlex/'));
    });

    test('it has one to five topics', () {
      final topics = RegExp(r'^topics:\n((?:  - .+\n)+)', multiLine: true)
          .firstMatch(text);
      expect(topics, isNotNull);
      final n = '  - '.allMatches(topics!.group(1)!).length;
      expect(n, inInclusiveRange(1, 5));
    });

    test('its description is 60 to 180 characters', () {
      final d = RegExp(r'^description: (.+)$', multiLine: true)
          .firstMatch(text)!
          .group(1)!;
      expect(d.length, inInclusiveRange(60, 180));
    });

    test('it declares the lexlegis executable', () {
      expect(text, contains('lexlegis: lexlegis'));
    });
  });

  group('workflows', () {
    final files = Directory('.github/workflows')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.yml'))
        .toList();

    test('CI, release and dependency review exist', () {
      final names = files.map((f) => f.uri.pathSegments.last).toSet();
      expect(names,
          containsAll(['ci.yml', 'release.yml', 'dependency-review.yml']));
    });

    test('every action is pinned to a full commit hash', () {
      for (final f in files) {
        for (final m
            in RegExp(r'uses: (\S+)').allMatches(f.readAsStringSync())) {
          expect(m.group(1)!, matches(RegExp(r'@[0-9a-f]{40}$')),
              reason: f.path);
        }
      }
    });

    test('every workflow sets least-privilege permissions', () {
      for (final f in files) {
        expect(f.readAsStringSync(), contains('permissions:\n  contents: read'),
            reason: f.path);
      }
    });

    test('the release workflow runs on tags and does a publish dry run', () {
      final t = read('.github/workflows/release.yml');
      expect(t, contains('tags: ["v*"]'));
      expect(t, contains('dart pub publish --dry-run'));
    });

    test('dependabot covers pub and GitHub Actions', () {
      final t = read('.github/dependabot.yml');
      expect(t, contains('package-ecosystem: pub'));
      expect(t, contains('package-ecosystem: github-actions'));
    });
  });

  group('documents', () {
    test('every relative link in the markdown files resolves', () {
      final docs = [
        File('README.md'),
        File('CONTRIBUTING.md'),
        File('example/README.md'),
        ...Directory('doc')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.md')),
      ];
      for (final f in docs) {
        for (final m in RegExp(r'\]\(([^)#\s:]+)(?:#[^)]*)?\)')
            .allMatches(f.readAsStringSync())) {
          final target = File(f.parent.uri.resolve(m.group(1)!).toFilePath());
          final dir = Directory(target.path);
          expect(target.existsSync() || dir.existsSync(), isTrue,
              reason: '${f.path} links to ${m.group(1)}');
        }
      }
    });

    test('the documentation index lists the example and every ADR', () {
      final index = read('doc/documentation_index.md');
      expect(index, contains('example/README.md'));
      for (final f in Directory('doc/adr').listSync().whereType<File>()) {
        expect(index, contains('adr/${f.uri.pathSegments.last}'));
      }
    });
  });

  group('example', () {
    final law = read('example/laws/wallet_test.dart');

    test('the faulty wallet fails with the reason check and exit 1', () async {
      final p = Project({'laws/wallet_test.dart': law});
      final r = await p.run(['--json=r.json']);
      expect(r.code, 1, reason: r.err);
      expect(r.out, contains('balance_never_negative'));
      expect(r.out, contains('LEXLEGIS_SEED=1'));
      expect(p.read('r.json'), contains('"reason": "check"'));
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('the README fix makes the law pass with exit 0', () async {
      expect(law, contains('amount > balance + 1'));
      final p = Project({
        'laws/wallet_test.dart': law.replaceAll('balance + 1', 'balance'),
      });
      final r = await p.run([]);
      expect(r.code, 0, reason: r.err);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
