import 'dart:convert';
import 'dart:io';

import 'package:lexlegis/src/cli/json.dart';
import 'package:lexlegis/src/record.dart';
import 'package:test/test.dart';

late Directory dir;
void setUp_() {
  dir = Directory.systemTemp.createTempSync('lexlegis-json-');
  addTearDown(() => dir.deleteSync(recursive: true));
}

String p(String name) => '${dir.path}/$name';

const report = '{"spec":"0.1","laws":[]}';

void main() {
  setUp(setUp_);

  group('jsonReport', () {
    test('writes the shape of the specification, with exact seeds', () {
      final laws = [
        LawRecord('a', 'passed', seed: '9223372036854775807', runs: 500),
        LawRecord(
          'w',
          'failed',
          seed: '48213',
          runs: 17,
          reason: 'check',
          message: 'balance is -1',
          steps: [
            RecordStep(
                'withdraw', {'amount': '101', 'note': r'"\ud800"'}, false),
            RecordStep('close', {}, true),
          ],
        ),
        LawRecord(
          'v',
          'failed',
          seed: '1',
          runs: 500,
          reason: 'vacuous',
          message: 'm',
          steps: [],
        ),
      ];
      expect(jsonReport(laws), '''
{
  "spec": "0.1",
  "laws": [
    {
      "name": "a",
      "status": "passed",
      "seed": 9223372036854775807,
      "runs": 500
    },
    {
      "name": "w",
      "status": "failed",
      "reason": "check",
      "message": "balance is -1",
      "seed": 48213,
      "runs": 17,
      "steps": [
        {
          "action": "withdraw",
          "input": {
            "amount": 101,
            "note": "\\ud800"
          },
          "rejected": false
        },
        {
          "action": "close",
          "input": {},
          "rejected": true
        }
      ]
    },
    {
      "name": "v",
      "status": "failed",
      "reason": "vacuous",
      "message": "m",
      "seed": 1,
      "runs": 500,
      "steps": []
    }
  ]
}
''');
    });

    test('no law gives an empty list', () {
      expect(jsonReport([]), '{\n  "spec": "0.1",\n  "laws": []\n}\n');
    });
  });

  group('clearJsonPath', () {
    test('a missing file is fine', () {
      expect(clearJsonPath(p('r.json')), isNull);
    });

    test('an earlier lexlegis report is removed', () {
      File(p('r.json')).writeAsStringSync(report);
      expect(clearJsonPath(p('r.json')), isNull);
      expect(File(p('r.json')).existsSync(), isFalse);
    });

    test('any other file stays, and the command must stop', () {
      for (final other in [
        'keep me',
        '[]',
        '{}',
        '{"laws":[],"spec":"0.1","x":1}',
        '{"laws":{},"spec":"0.1"}',
        '{"laws":[],"spec":1}',
        '',
      ]) {
        File(p('r.json')).writeAsStringSync(other);
        final why = clearJsonPath(p('r.json'));
        expect(why, contains('not a lexlegis report'), reason: other);
        expect(File(p('r.json')).readAsStringSync(), other);
      }
    });

    test('a directory, or a link, at the path stays', () {
      Directory(p('d')).createSync();
      expect(clearJsonPath(p('d')), contains('not a lexlegis report'));
      File(p('real.json')).writeAsStringSync(report);
      Link(p('l.json')).createSync(p('real.json'));
      expect(clearJsonPath(p('l.json')), contains('not a lexlegis report'));
      expect(File(p('real.json')).existsSync(), isTrue);
      Link(p('dangling.json')).createSync(p('nowhere'));
      expect(
          clearJsonPath(p('dangling.json')), contains('not a lexlegis report'));
    });

    test(
        'a missing directory, or a file instead of a directory, gives a reason',
        () {
      expect(clearJsonPath(p('no/r.json')),
          contains('is missing or not a directory'));
      File(p('f')).writeAsStringSync('x');
      expect(clearJsonPath(p('f/r.json')),
          contains('is missing or not a directory'));
    });

    test('the probe leaves nothing behind', () {
      clearJsonPath(p('r.json'));
      expect(dir.listSync(), isEmpty);
    });
  });

  group('writeJson', () {
    test('writes the file with mode 0600 and leaves no temporary file', () {
      expect(writeJson(p('r.json'), 'text\n'), isNull);
      expect(File(p('r.json')).readAsStringSync(), 'text\n');
      expect(File(p('r.json')).statSync().mode & 0x1ff, 0x180);
      expect(dir.listSync().map((e) => e.path), [p('r.json')]);
    });

    test('a file that appeared at the path stays', () {
      File(p('r.json')).writeAsStringSync('mine');
      final why = writeJson(p('r.json'), 'text');
      expect(why, contains('appeared while the laws ran'));
      expect(File(p('r.json')).readAsStringSync(), 'mine');
      expect(dir.listSync().map((e) => e.path), [p('r.json')]);
    });

    test('a path in a missing directory gives a reason', () {
      expect(writeJson(p('no/r.json'), 'x'), contains('cannot write'));
    });
  });

  test('the report is valid JSON', () {
    final laws = [LawRecord('a', 'passed', seed: '1', runs: 2)];
    expect(jsonDecode(jsonReport(laws)), isA<Map<String, Object?>>());
  });
}
