import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:topsheet/data/departments.dart';
import 'package:topsheet/data/recall_store.dart';
import 'package:topsheet/db/app_database.dart';
import 'package:topsheet/models/topsheet_data.dart';
import 'package:topsheet/pdf/topsheet_pdf.dart';
import 'package:topsheet/utils/safe_filename.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pending draft saves are ordered before a clear', () async {
    SharedPreferences.setMockInitialValues({});
    final store = RecallStore.instance;
    await Future.wait([
      store.saveDraft({'exptName': 'Draft'}),
      store.clearDraft(),
    ]);
    expect(await store.loadDraft(), isNull);
  });

  test('replaces a library entry without adding a duplicate', () async {
    SharedPreferences.setMockInitialValues({});
    final store = RecallStore.instance;

    await store.addRecentPdf(path: '/old.pdf', name: 'Old');
    await store.addRecentPdf(path: '/other.pdf', name: 'Other');
    final replaced = await store.replaceRecentPdf(
      oldPath: '/old.pdf',
      path: '/new.pdf',
      name: 'Updated',
      formData: {'exptName': 'Updated'},
    );

    expect(replaced, isTrue);
    final entries = await store.recentPdfs();
    expect(entries, hasLength(2));
    expect(entries[0]['path'], '/other.pdf');
    expect(entries[1]['path'], '/new.pdf');
    expect(entries[1]['name'], 'Updated');
  });

  test('ignores malformed persisted library entries', () async {
    SharedPreferences.setMockInitialValues({
      'recentPdfs': jsonEncode([
        {
          'path': '/valid.pdf',
          'name': 'Valid',
          'generatedAt': '2026-08-22T10:00:00.000',
          'formData': {'exptName': 'Valid'},
        },
        {'path': 7},
        'not a map',
        {'name': 'missing path'},
      ]),
    });

    final entries = await RecallStore.instance.recentPdfs();
    expect(entries, hasLength(1));
    expect(entries.single['path'], '/valid.pdf');
    expect(entries.single['name'], 'Valid');
  });

  test('ignores malformed drafts and suggestions', () async {
    SharedPreferences.setMockInitialValues({
      'draft': '{not valid json',
      'recall_teacherName': jsonEncode([1, null, ' Teacher ', '']),
    });

    expect(await RecallStore.instance.loadDraft(), isNull);
    expect(await RecallStore.instance.suggestionsFor('teacherName'), [
      'Teacher',
    ]);
  });

  test('sanitizes filenames for share and download', () {
    final name = safePdfFileName('A/B:C*D"?');
    expect(name, endsWith('.pdf'));
    expect(name, isNot(contains('/')));
    expect(name, isNot(contains(':')));
    expect(name, isNot(contains('*')));
    expect(safePdfFileName(''), 'topsheet.pdf');
  });

  group('TopsheetData JSON round-trip', () {
    test('migrates numeric rolls and rejects non-decimal values', () {
      expect(TopsheetData.fromJson({'boardRoll': 123}).boardRoll, '123');
      expect(isDecimalDigits('00123'), isTrue);
      expect(isDecimalDigits('-1'), isFalse);
      expect(isDecimalDigits('0x10'), isFalse);
    });

    test('preserves every field through toJson/fromJson', () {
      final date = DateTime(2026, 8, 22);
      final data = TopsheetData(
        department: const Department(
          shortName: 'CST',
          longName: 'Computer Science and Technology',
          code: 85,
        ),
        subject: const Subject(
          code: 66651,
          name: 'Computer Networks',
          deptCode: 85,
          semester: 5,
        ),
        exptNo: 7,
        exptName: 'OSI Model Study',
        dateOfExpt: date,
        submissionDate: date.add(const Duration(days: 7)),
        studentName: 'Test Student',
        studentIndex: '123456',
        boardRoll: '00654321',
        semester: '5th',
        batch: '2022-CST-A',
        teacherName: 'Test Teacher',
        teacherRole: 'Assistant Professor',
        teacherDepartment: 'CST',
      );

      final restored = TopsheetData.fromJson(data.toJson());

      expect(restored.department?.code, data.department!.code);
      expect(restored.department?.shortName, data.department!.shortName);
      expect(restored.subject?.name, data.subject!.name);
      expect(restored.exptNo, 7);
      expect(restored.exptName, 'OSI Model Study');
      expect(restored.dateOfExpt, date);
      expect(restored.submissionDate, date.add(const Duration(days: 7)));
      expect(restored.studentIndex, '123456');
      expect(restored.boardRoll, '00654321');
      expect(restored.hasMatchingSubject, isTrue);
      restored.semester = '6th';
      expect(restored.hasMatchingSubject, isFalse);
      expect(restored.teacherDepartment, 'CST');
    });

    test('survives empty/partial data', () {
      final restored = TopsheetData.fromJson(TopsheetData().toJson());
      expect(restored.department, isNull);
      expect(restored.subject, isNull);
      expect(restored.exptNo, isNull);
      expect(restored.exptName, isEmpty);
      expect(restored.dateOfExpt, isNull);
      expect(restored.studentName, isEmpty);
    });
  });

  group('generateTopsheetPdf', () {
    test('embeds shaped Bengali text as a PDF image', () async {
      final font = FontLoader('NotoSansBengali')
        ..addFont(rootBundle.load('assets/fonts/NotoSansBengali-Variable.ttf'));
      await font.load();
      final bytes = await generateTopsheetPdf(
        TopsheetData(exptName: 'বাংলা পরীক্ষণ', studentName: 'শ্রেয়া'),
      );
      expect(latin1.decode(bytes), matches(RegExp(r'/Subtype\s*/Image\b')));
    });
    // Exercises the isolate path end-to-end: snapshot crossing the
    // isolate boundary must be primitive-only and produce valid PDF bytes.
    test('produces a non-empty PDF on a background isolate', () async {
      final bytes = await generateTopsheetPdf(
        TopsheetData(
          department: const Department(
            shortName: 'CST',
            longName: 'Computer Science and Technology',
            code: 85,
          ),
          exptName: 'Isolate smoke test',
          semester: '1st',
        ),
      );
      expect(bytes, isNotEmpty);
      expect(bytes.sublist(0, 4), equals([0x25, 0x50, 0x44, 0x46])); // %PDF
    });

    test('handles long content without a layout failure', () async {
      final long = List.filled(220, 'Long content').join(' ');
      final bytes = await generateTopsheetPdf(
        TopsheetData(
          department: const Department(
            shortName: 'CST',
            longName: 'Computer Science and Technology',
            code: 85,
          ),
          subject: const Subject(
            code: 66651,
            name: 'Computer Networks',
            deptCode: 85,
            semester: 5,
          ),
          exptNo: 1,
          exptName: long,
          dateOfExpt: DateTime(2026, 8, 22),
          submissionDate: DateTime(2026, 8, 29),
          studentName: long,
          studentIndex: '123456',
          boardRoll: '654321',
          semester: '5th',
          batch: '2022-CST-A',
          teacherName: long,
          teacherRole: 'Assistant Professor',
          teacherDepartment: 'CST',
          instituteName: long,
          instituteAddress: long,
          instituteWebsite: long,
        ),
      );
      expect(bytes, isNotEmpty);
    });
  });
}
